"""HTTP client shared by all the downloads: how fast, how many at a time and how patiently the servers are asked.

These servers are free and shared. The limits below are the ones to keep: every request of the workshop goes through
this module. What is already in data/ is never asked again: each data set checks its own files first.
"""

import hashlib
import math
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass

import requests

USER_AGENT = "route3d-build/1.0"  # generic on purpose: it says nothing about the person who runs the workshop

# IGN and OSRM
REQUESTS_PER_SECOND = 8  # all threads together
ATTEMPTS = 7
TIMEOUT = 90  # s
THREADS = 6
MANY_THREADS = 8  # for the big pictures, each of which keeps the server busy for a long time

# Overpass (OpenStreetMap)
KUMI = "https://overpass.kumi.systems/api/interpreter"
MAIN = "https://overpass-api.de/api/interpreter"
PRIVATE_COFFEE = "https://overpass.private.coffee/api/interpreter"

# free models, photos of materials
SMALL_TIMEOUT = 60  # s
FILE_ATTEMPTS = 5
FILE_TIMEOUT = 120  # s
FILE_THREADS = 6
BLOCK = 1 << 20

SESSION = requests.Session()
SESSION.headers["User-Agent"] = USER_AGENT


class DownloadError(RuntimeError):
    """A server refused, or answered something else than what was asked."""


class _Turns:
    """Spaces out the requests of all the threads."""

    def __init__(self, per_second):
        self.interval = 1 / per_second
        self.lock = threading.Lock()
        self.next = 0.0

    def wait(self):
        with self.lock:
            turn = max(time.monotonic(), self.next)
            self.next = turn + self.interval
        time.sleep(max(0, turn - time.monotonic()))


_turns = _Turns(REQUESTS_PER_SECOND)


def in_parallel(function, items, threads=THREADS):
    with ThreadPoolExecutor(threads) as pool:
        return list(pool.map(function, items))


def get(url, params=None):
    """Answer to a request, at the limited rate. After a refusal, waits longer and longer, or the delay that the server
    asks for."""
    for attempt in range(ATTEMPTS):
        _turns.wait()
        pause = 2**attempt
        try:
            answer = SESSION.get(url, params=params, timeout=TIMEOUT)
            if answer.status_code == 200:
                return answer
            error = f"HTTP {answer.status_code}"
            asked_pause = answer.headers.get("Retry-After", "")
            if asked_pause.isdigit():
                pause = max(pause, int(asked_pause))
        except requests.RequestException as refusal:
            error = str(refusal)
        time.sleep(pause)
    raise DownloadError(f"{url} : {error}")


def get_once(url):
    """Answer to a small request, whether it is accepted or refused."""
    return SESSION.get(url, timeout=SMALL_TIMEOUT)


@dataclass(frozen=True)
class Overpass:
    """Servers of OpenStreetMap asked in turn, until one of them gives a whole answer."""

    servers: tuple
    attempts: int
    timeout: float  # s
    pause: float  # s, longer by as much after each failure
    longest_pause: float = math.inf  # s
    threads: int = 3

    def ask(self, query, first=0):
        """`first`: rank of the first server, so that the threads do not all ask the same one. None if they all fail."""
        for attempt in range(self.attempts):
            try:
                server = self.servers[(first + attempt) % len(self.servers)]
                answer = SESSION.post(server, data={"data": query}, timeout=self.timeout)
                if answer.status_code == 200 and "remark" not in answer.json():  # a remark: the server gave up halfway
                    return answer
            except (requests.RequestException, ValueError):
                pass  # the next server may answer
            time.sleep(min(self.longest_pause, self.pause * (attempt + 1)))
        return None


def _digest(file, expected):
    """Fingerprint of a file, of the same kind as the expected one: SHA-256 or MD5."""
    with file.open("rb") as content:
        return hashlib.file_digest(content, "sha256" if len(expected) == 64 else "md5").hexdigest()


def _fetch_rest(url, part):
    """Adds to `part` what it still lacks; raises an exception of requests if the server does not send all of it."""
    already = part.stat().st_size if part.exists() else 0
    headers = {"Accept-Encoding": "identity"}  # sizes and positions are then those of the file itself
    if already:
        headers["Range"] = f"bytes={already}-"
    with SESSION.get(url, headers=headers, stream=True, timeout=FILE_TIMEOUT) as answer:
        answer.raise_for_status()
        resumed = answer.status_code == 206
        size = answer.headers.get("Content-Length", "")
        received = 0
        with part.open("ab" if resumed else "wb") as out:
            for block in answer.iter_content(BLOCK):
                received += out.write(block)
        if size.isdigit() and "Content-Encoding" not in answer.headers and received != int(size):
            raise requests.ConnectionError(f"{received} bytes instead of {size}")


def download_file(url, target, expected=None):
    """Puts a file at its place, unless it is already there and intact.

    `expected`: its SHA-256 or MD5 fingerprint. The file is written under another name until it is complete; if the
    connection breaks, the next attempt resumes where the last one stopped. So does the next run of the workshop, but
    only when a fingerprint can tell that the two halves belong together.
    """
    if target.exists() and (not expected or _digest(target, expected) == expected):
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    part = target.with_name(target.name + ".part")
    if not expected:
        part.unlink(missing_ok=True)
    for attempt in range(FILE_ATTEMPTS):
        try:
            _fetch_rest(url, part)
            if not expected or _digest(part, expected) == expected:
                part.replace(target)
                return
            part.unlink()  # damaged: from the beginning
        except requests.HTTPError as refusal:
            if refusal.response.status_code == 416:  # nothing left to send, and yet the file was not accepted
                part.unlink(missing_ok=True)
        except requests.RequestException:
            pass  # what has arrived stays in `part`
        time.sleep(2**attempt)
    raise DownloadError(f"cannot download: {url}")
