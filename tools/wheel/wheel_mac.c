// Logitech G923 steering wheel (PlayStation / PC) for the game, on a Mac: reads its controls and drives its motor.
//
// Neither macOS nor Godot can drive the force feedback of this wheel. This small program talks to the wheel directly
// over USB (IOHIDManager), without installing anything in the system. The game starts it, writes to its input and reads
// its output; it stops with the game, motor off.
//
// The game writes one line per order:
//   F torque stiffness damping friction vibration frequency slope angle
//                                      forces, from 0 to 1 (torque: from -1, right, to 1, left; frequency in Hz);
//                                      slope: what the torque loses per degree away from that angle, where it was
//                                      computed
//   A degrees                          range of the wheel, from one stop to the other (40 to 900)
//   L n                                rev lights (0 to 5)
// It answers:
//   E state                            absent, connected, refused (no access right), busy, switching
//   V angle throttle brake clutch buttons dpad
//                                      angle in degrees, positive to the left; pedals from 0 to 1; buttons in
//                                      hexadecimal
//
// Safety: without an order from the game for a quarter of a second, the forces drop to zero.
//
// To compile: tools/wheel/build.sh
#include <IOKit/hid/IOHIDManager.h>
#include <math.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

enum { LOGITECH = 0x046d, MODE_PC = 0xc266, MODE_PS = 0xc267 };
#define PERIOD 0.004      // the forces are computed every 4 ms
#define SILENCE 0.25      // no news from the game: no more force (s)
#define SMOOTHING 0.008   // of the torque asked by the game (s)
#define THRESHOLD 0.04    // small forces start from here: below, the motor does not overcome its own friction
#define READINGS 0.003    // the game does not need to be told more often (s)

// What the game asks for: see the order F.
typedef struct {
	double torque, stiffness, damping, friction, vibration, frequency, slope, angle;
} Forces;

// Shared between the threads, under the lock.
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static IOHIDDeviceRef wheel;      // the open wheel, or NULL
static int range = 900;           // degrees
static int must_prepare = 1;      // range and spring to be sent to the wheel again
static int lights;
static Forces asked;
static double asked_at = -10.0;
static double angle, speed;       // degrees, degrees per second
static double read_at;
static int was_read;              // at least one state received

static uint8_t buffer[64];
static volatile sig_atomic_t done;

static double now(void) {
	return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) * 1e-9;
}

static double clamp(double x, double a, double b) {
	return x < a ? a : x > b ? b : x;
}

static void say(const char *text) {
	printf("%s\n", text);
	fflush(stdout);
}

// ------------------------------------------------------------------ to the wheel

// An order of 7 bytes at most, filled with zeros up to the size that the wheel expects.
static IOReturn send(IOHIDDeviceRef d, const uint8_t *o, int n) {
	uint8_t r[16] = {0};
	memcpy(r, o, n);
	return IOHIDDeviceSetReport(d, kIOHIDReportTypeOutput, 0, r, sizeof r);
}

#define ORDER(d, ...) send(d, (const uint8_t[]){__VA_ARGS__}, sizeof((const uint8_t[]){__VA_ARGS__}))

static void prepare(IOHIDDeviceRef d, int degrees) {
	ORDER(d, 0xf5);                               // factory centring spring: off
	ORDER(d, 0xf8, 0x81, degrees & 0xff, degrees >> 8);// range
	ORDER(d, 0x0d, 0x00);
	ORDER(d, 0x11, 0x08, 0x80, 0x80);             // constant force, zero
}

static void release(IOHIDDeviceRef d) {
	ORDER(d, 0xf3);                               // all forces stopped
	ORDER(d, 0xf8, 0x12, 0);
	ORDER(d, 0xfe, 0x0d, 0x04, 0x04, 0x60);       // the factory spring comes back, soft
	ORDER(d, 0x14);
}

// ------------------------------------------------------------------ forces

// Everything the motor needs to know, copied at once so that the lock is only held for an instant.
typedef struct {
	IOHIDDeviceRef wheel;     // to be released after use, or NULL
	int range, must_prepare, lights, was_read;
	Forces asked;
	double angle, speed;
} Snapshot;

static Snapshot look(double t) {
	pthread_mutex_lock(&lock);
	Snapshot s = {
		.wheel = wheel, .range = range, .must_prepare = must_prepare, .lights = lights, .was_read = was_read,
		.asked = t - asked_at > SILENCE ? (Forces){0} : asked,
		.angle = angle, .speed = speed * exp(-(t - read_at) * 40.0),
	};
	if (wheel) CFRetain(wheel);
	must_prepare = 0;
	pthread_mutex_unlock(&lock);
	return s;
}

// What carries over from one computation to the next.
typedef struct {
	double torque, angle;     // asked by the game, smoothed
	double phase;             // of the vibration
} Motor;

// Force to be applied now, from -1 to 1.
static double next_force(Motor *m, const Snapshot *s, double dt) {
	const Forces *o = &s->asked;
	double share = 1.0 - exp(-dt / SMOOTHING);
	m->torque += (o->torque - m->torque) * share;
	m->angle += (o->angle - m->angle) * share;
	m->phase = fmod(m->phase + o->frequency * dt, 1.0);
	// the slope stays ahead of the game, which answers late
	double torque = m->torque - (s->was_read ? clamp(o->slope * (s->angle - m->angle), -0.4, 0.4) : 0.0);
	double force = torque + THRESHOLD * tanh(torque / 0.05);
	if (s->was_read) {
		force -= o->stiffness * tanh(s->angle / 25.0) + o->damping * clamp(s->speed / 900.0, -1.0, 1.0)
			+ o->friction * tanh(s->speed / 25.0);
	}
	force = clamp(force, -1.0, 1.0) + o->vibration * sin(2.0 * M_PI * m->phase);
	return clamp(force, -1.0, 1.0);
}

// Thread of the motor: whatever depends on the position of the wheel is computed here, without waiting for the next
// frame of the game.
static void *drive_motor(void *nothing) {
	Motor motor = {0};
	double before = now();
	int level_sent = -1, lights_sent = -1;
	while (!done) {
		usleep((useconds_t)(PERIOD * 1e6));
		double t = now(), dt = clamp(t - before, 0.001, 0.05);
		before = t;
		Snapshot s = look(t);
		if (!s.wheel) {
			level_sent = lights_sent = -1;
			motor.torque = 0.0;
			continue;
		}
		if (s.must_prepare) {
			prepare(s.wheel, s.range);
			level_sent = -1;
		}
		int level = 128 + (int)lround(next_force(&motor, &s, dt) * 127.0);
		if (level != level_sent && ORDER(s.wheel, 0x11, 0x08, level, 0x80) == kIOReturnSuccess) level_sent = level;
		if (s.lights != lights_sent && ORDER(s.wheel, 0xf8, 0x12, (1 << s.lights) - 1) == kIOReturnSuccess) {
			lights_sent = s.lights;
		}
		CFRelease(s.wheel);
	}
	return nothing;
}

// ------------------------------------------------------------------ from the wheel

static void on_state(const uint8_t *r, long n) {
	static uint8_t last[12];
	static double told_at;
	if (n < 12) return;
	double t = now();
	pthread_mutex_lock(&lock);
	double a = (32767.5 - (r[4] | r[5] << 8)) / 32767.5 * range * 0.5;
	double dt = t - read_at;
	if (was_read && dt > 0.0002) speed += ((a - angle) / dt - speed) * (1.0 - exp(-dt / 0.012));
	angle = a;
	read_at = t;
	was_read = 1;
	pthread_mutex_unlock(&lock);
	if (told_at > 0.0 && (!memcmp(last, r, 9) || (!memcmp(last, r, 4) && t - told_at < READINGS))) return;
	memcpy(last, r, 9);
	told_at = t;
	unsigned buttons = (r[0] >> 4) | (r[1] << 4) | (r[2] << 12) | ((r[3] & 0x1f) << 20);
	double throttle = (255 - r[6]) / 255.0, brake = (255 - r[7]) / 255.0, clutch = (255 - r[8]) / 255.0;
	printf("V %.3f %.3f %.3f %.3f %x %d\n", a, throttle, brake, clutch, buttons, r[0] & 15);
	fflush(stdout);
}

static void on_report(void *c, IOReturn e, void *d, IOHIDReportType type, uint32_t id, uint8_t *r, CFIndex n) {
	if (e == kIOReturnSuccess) on_state(r, n);
}

static int number(IOHIDDeviceRef d, CFStringRef key) {
	int x = 0;
	CFTypeRef v = IOHIDDeviceGetProperty(d, key);
	if (v && CFGetTypeID(v) == CFNumberGetTypeID()) CFNumberGetValue(v, kCFNumberIntType, &x);
	return x;
}

static void refuse(IOReturn e) {
	fprintf(stderr, "cannot open the wheel: 0x%08x\n", e);
	say(e == kIOReturnNotPermitted ? "E refused" : "E busy");
}

static void on_arrival(void *c, IOReturn e, void *m, IOHIDDeviceRef d) {
	int product = number(d, CFSTR(kIOHIDProductIDKey));
	if (product == MODE_PS) {      // plugged in PlayStation mode: it disconnects and comes back in PC mode
		if (!IOHIDDeviceConformsTo(d, kHIDPage_GenericDesktop, kHIDUsage_GD_Joystick)) return;
		IOReturn r = IOHIDDeviceOpen(d, kIOHIDOptionsTypeNone);
		if (r != kIOReturnSuccess) {
			refuse(r);
			return;
		}
		uint8_t o[8] = {0x30, 0xf8, 0x09, 0x07, 0x01, 0x01, 0x00, 0x00};
		say("E switching");
		for (int i = 0; i < 10; i++) {
			if (IOHIDDeviceSetReport(d, kIOHIDReportTypeOutput, 0x30, o, sizeof o) == kIOReturnSuccess) break;
			usleep(400000);
		}
		return;
	}
	if (wheel || number(d, CFSTR(kIOHIDPrimaryUsagePageKey)) != kHIDPage_GenericDesktop) return;
	IOReturn r = IOHIDDeviceOpen(d, kIOHIDOptionsTypeNone);
	if (r != kIOReturnSuccess) {
		refuse(r);
		return;
	}
	IOHIDDeviceRegisterInputReportCallback(d, buffer, sizeof buffer, on_report, NULL);
	pthread_mutex_lock(&lock);
	wheel = (IOHIDDeviceRef)CFRetain(d);
	was_read = 0;
	must_prepare = 1;
	pthread_mutex_unlock(&lock);
	say("E connected");      // the wheel then sends its state continuously
}

static void on_removal(void *c, IOReturn e, void *m, IOHIDDeviceRef d) {
	if (d != wheel) return;
	pthread_mutex_lock(&lock);
	CFRelease(wheel);
	wheel = NULL;
	was_read = 0;
	pthread_mutex_unlock(&lock);
	say("E absent");
}

// ------------------------------------------------------------------ from the game

static void *listen(void *loop) {
	char line[256];
	while (!done && fgets(line, sizeof line, stdin)) {
		double x[8] = {0};
		int n = sscanf(line + 1, "%lf %lf %lf %lf %lf %lf %lf %lf", x, x + 1, x + 2, x + 3, x + 4, x + 5, x + 6, x + 7);
		for (int i = 0; i < 8; i++) if (!isfinite(x[i])) x[i] = 0.0;
		pthread_mutex_lock(&lock);
		if (line[0] == 'F' && n == 8) {
			asked = (Forces){
				.torque = clamp(x[0], -1, 1), .stiffness = clamp(x[1], 0, 1), .damping = clamp(x[2], 0, 1),
				.friction = clamp(x[3], 0, 1), .vibration = clamp(x[4], 0, 1), .frequency = clamp(x[5], 0, 120),
				.slope = clamp(x[6], 0, 0.1), .angle = clamp(x[7], -500, 500),
			};
			asked_at = now();
		} else if (line[0] == 'A' && n >= 1) {
			range = (int)clamp(x[0], 40, 900);
			must_prepare = 1;
		} else if (line[0] == 'L' && n >= 1) {
			lights = (int)clamp(x[0], 0, 5);
		}
		pthread_mutex_unlock(&lock);
	}
	done = 1;      // the game is closed
	CFRunLoopStop((CFRunLoopRef)loop);
	return NULL;
}

static void stop(int s) {
	done = 1;
}

static void watch(CFRunLoopTimerRef t, void *c) {
	if (done) CFRunLoopStop(CFRunLoopGetCurrent());
}

// Called back when a wheel arrives or leaves, in one mode or the other.
static void watch_for_wheels(void) {
	IOHIDManagerRef manager = IOHIDManagerCreate(kCFAllocatorDefault, kIOHIDOptionsTypeNone);
	CFMutableArrayRef wanted = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	int vendor = LOGITECH, modes[] = {MODE_PC, MODE_PS};
	for (int i = 0; i < 2; i++) {
		CFMutableDictionaryRef model = CFDictionaryCreateMutable(
			NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
		CFDictionarySetValue(model, CFSTR(kIOHIDVendorIDKey), CFNumberCreate(NULL, kCFNumberIntType, &vendor));
		CFDictionarySetValue(model, CFSTR(kIOHIDProductIDKey), CFNumberCreate(NULL, kCFNumberIntType, &modes[i]));
		CFArrayAppendValue(wanted, model);
	}
	IOHIDManagerSetDeviceMatchingMultiple(manager, wanted);
	IOHIDManagerRegisterDeviceMatchingCallback(manager, on_arrival, NULL);
	IOHIDManagerRegisterDeviceRemovalCallback(manager, on_removal, NULL);
	IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
}

int main(void) {
	signal(SIGTERM, stop);
	signal(SIGINT, stop);
	signal(SIGHUP, stop);
	signal(SIGPIPE, SIG_IGN);
	watch_for_wheels();
	CFRunLoopTimerRef timer = CFRunLoopTimerCreate(NULL, CFAbsoluteTimeGetCurrent() + 0.1, 0.1, 0, 0, watch, NULL);
	CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, kCFRunLoopDefaultMode);
	pthread_t motor, orders;
	pthread_create(&motor, NULL, drive_motor, NULL);
	pthread_create(&orders, NULL, listen, CFRunLoopGetCurrent());
	CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.3, false);
	if (!wheel) say("E absent");
	while (!done) CFRunLoopRunInMode(kCFRunLoopDefaultMode, 1.0, false);
	pthread_join(motor, NULL);
	if (wheel) release(wheel);
	return 0;
}
