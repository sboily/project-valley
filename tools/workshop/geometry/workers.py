"""Shares work between processes that see the memory of the main one.

The scenery being built weighs several gigabytes: sending it to the workers would cost more than their work. They are
therefore forked, and use what the main process holds without copying it. `_work` is the only global state of the
"geometry" step: it stays empty in the main process, and each worker receives in it, when it starts, the function to
call.
"""

import multiprocessing

_work = None


def _start(work):
    global _work
    _work = work


def _run(item):
    return _work(item)


def share_out(work, items, processes, chunksize=4):
    """[work(item) for item in items], in several processes. `work` may be a method or a closure: it is not copied."""
    with multiprocessing.get_context("fork").Pool(processes, _start, (work,)) as pool:
        return pool.map(_run, items, chunksize=chunksize)
