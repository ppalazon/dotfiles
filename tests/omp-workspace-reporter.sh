#!/usr/bin/env bash
set -euo pipefail

# Exercises the launcher's Herdr supervisor without Bubblewrap: a plain child stands in for the sandbox.
launcher=$(realpath "$(dirname "${BASH_SOURCE[0]}")/../scripts/bin/py/omp-workspace")
python3 - "$launcher" <<'PY'
import importlib.machinery
import importlib.util
import os
from pathlib import Path
import signal
import stat
import sys
import tempfile
import threading

loader = importlib.machinery.SourceFileLoader('omp_workspace', sys.argv[1])
module = importlib.util.module_from_spec(importlib.util.spec_from_loader('omp_workspace', loader))
loader.exec_module(module)

with tempfile.TemporaryDirectory(prefix='omp-workspace-reporter-') as temporary:
    base = Path(temporary)
    log = base / 'calls'
    fake = base / 'herdr'
    fake.write_text('#!/usr/bin/env bash\nprintf "%s\\037" "$@" >> "$FAKE_HERDR_LOG"\nprintf "\\n" >> "$FAKE_HERDR_LOG"\n'
                    'exit "${FAKE_HERDR_EXIT:-0}"\n')
    fake.chmod(0o755)
    os.environ['FAKE_HERDR_LOG'] = str(log)
    reporter = module.Reporter(str(fake), 'w1:p2')

    def calls():
        if not log.exists():
            return []
        return [line.split('\x1f')[:-1] for line in log.read_text().splitlines()]

    def option(call, name):
        for index, value in enumerate(call):
            if value == name:
                return call[index + 1]
            if value.startswith(name + '='):
                return value.split('=', 1)[1]
        raise AssertionError((name, call))

    def run(script, expected=0):
        log.unlink(missing_ok=True)
        code = module.run_sandboxed(['/usr/bin/bash', '-c', script], dict(os.environ), reporter)
        assert code == expected, (script, code)
        return calls()

    # Valid reports arrive in order, carry the host-owned identity, and end with a release.
    seen = run('''
printf '%s\\n' '{"state":"working"}' >&3; sleep 0.4
printf '%s\\n' '{"state":"blocked","message":"needs input"}' >&3; sleep 0.4
printf '%s\\n' '{"state":"idle"}' >&3; sleep 0.4
''')
    assert [c[1] for c in seen] == ['report-agent'] * 3 + ['release-agent'], seen
    assert all(c[0] == 'pane' and c[2] == 'w1:p2' for c in seen), seen
    assert [option(c, '--state') for c in seen[:3]] == ['working', 'blocked', 'idle'], seen
    assert option(seen[1], '--message') == 'needs input'
    assert all(option(c, '--source') == 'omp-workspace' and option(c, '--agent') == 'omp-workspace' for c in seen)
    seqs = [int(option(c, '--seq')) for c in seen]
    assert seqs == sorted(set(seqs)), seqs
    assert all('--' not in c for c in seen), 'resume argv must never be sent'

    # Malformed, unknown and oversized input is dropped; control characters are scrubbed.
    seen = run('''
printf 'not json\\n' >&3
printf '%s\\n' '{"state":"bogus"}' '{"state":["idle"]}' '[]' '{"state":"idle","message":5}' >&3
head -c 5000 /dev/zero | tr '\\0' x >&3; printf '\\n' >&3
printf '%s\\n' '{"state":"idle","message":"a\\u0007b\\u2028c"}' >&3; sleep 0.4
''')
    assert [c[1] for c in seen] == ['report-agent', 'release-agent'], seen
    assert option(seen[0], '--state') == 'idle' and option(seen[0], '--message') == 'a b c', seen
    long_message = run('''printf '%s\\n' "{\\"state\\":\\"idle\\",\\"message\\":\\"$(head -c 500 /dev/zero | tr '\\0' m)\\"}" >&3; sleep 0.4''')
    assert len(option(long_message[0], '--message')) == 120

    # Exit status, signals and failing Herdr calls do not change what the workspace returns.
    run('exit 37', expected=37)
    run('kill -9 $$', expected=137)
    os.environ['FAKE_HERDR_EXIT'] = '1'
    run('printf \'%s\\n\' \'{"state":"working"}\' >&3; sleep 0.4; exit 5', expected=5)
    del os.environ['FAKE_HERDR_EXIT']

    # Only the report pipe crosses the exec boundary, and supervisor signals reach the child.
    leaked = (base / 'leaked').open('w')
    os.set_inheritable(leaked.fileno(), True)
    run(f'for fd in /proc/self/fd/*; do t=$(readlink "$fd" || true); '
        f'case "$t" in *"{leaked.name}"*) exit 99;; esac; done; test -p /proc/self/fd/3 || exit 98')
    leaked.close()
    handlers = {n: signal.getsignal(n) for n in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGTSTP)}
    timer = threading.Timer(0.5, os.kill, (os.getpid(), signal.SIGTERM))
    timer.start()
    run('sleep 30', expected=128 + signal.SIGTERM)
    timer.join()
    assert handlers == {n: signal.getsignal(n) for n in handlers}, 'supervisor left signal handlers installed'

    # Reporter activation requires a real Herdr pane and a usable absolute binary.
    original = dict(os.environ)
    try:
        for key in ('HERDR_ENV', 'HERDR_PANE_ID', 'HERDR_BIN_PATH'):
            os.environ.pop(key, None)
        assert module.herdr_reporter() is None
        os.environ.update(HERDR_ENV='1', HERDR_PANE_ID='w1:p2', HERDR_BIN_PATH=str(fake))
        assert module.herdr_reporter() == module.Reporter(str(fake), 'w1:p2')
        for key, value in (('HERDR_ENV', '0'), ('HERDR_PANE_ID', '-w1'), ('HERDR_PANE_ID', 'w1 p2'),
                           ('HERDR_PANE_ID', ''), ('HERDR_BIN_PATH', 'herdr'), ('HERDR_BIN_PATH', str(base)),
                           ('HERDR_BIN_PATH', str(base / 'missing'))):
            os.environ.update({'HERDR_ENV': '1', 'HERDR_PANE_ID': 'w1:p2', 'HERDR_BIN_PATH': str(fake), key: value})
            assert module.herdr_reporter() is None, (key, value)
        plain = base / 'plain'
        plain.write_text('')
        plain.chmod(stat.S_IRUSR | stat.S_IWUSR)
        os.environ.update(HERDR_ENV='1', HERDR_PANE_ID='w1:p2', HERDR_BIN_PATH=str(plain))
        assert module.herdr_reporter() is None
    finally:
        os.environ.clear()
        os.environ.update(original)
    print('✅ PASS: Herdr reporter validation, relay ordering, release, exit codes, fd and signal hygiene')
PY
