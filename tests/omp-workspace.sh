#!/usr/bin/env bash
set -euo pipefail

# These tests use disposable sentinels, never real host credentials.
launcher=$(realpath "$(dirname "${BASH_SOURCE[0]}")/../scripts/bin/py/omp-workspace")
python3 - "$launcher" <<'PY'
import errno
import hashlib
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile

launcher = Path(sys.argv[1])
home = Path.home()
state_root = home / '.local/state/omp-workspaces'
states = []
os.environ.update(GIT_CONFIG_GLOBAL='/dev/null', GIT_CONFIG_NOSYSTEM='1', GIT_TEMPLATE_DIR='')

def run(project, *command, expected=0, environment=None, descriptors=(), executable=launcher):
    result = subprocess.run([str(executable), 'shell', *command], cwd=project,
                            env=environment, pass_fds=descriptors, text=True, capture_output=True)
    if expected is not None:
        assert result.returncode == expected, (command, result.returncode, result.stdout, result.stderr)
    return result

def state(project):
    path = state_root / hashlib.sha256(os.fsencode(project.resolve())).hexdigest()
    states.append(path)
    return path

def denied(project, *command, **kwargs):
    result = run(project, *command, expected=None, **kwargs)
    assert result.returncode != 0, (project, command, result.stdout)
    return result

with tempfile.TemporaryDirectory(prefix='omp-workspace-test-') as temporary:
    base = Path(temporary)
    project = base / 'project with spaces'
    other = base / 'other-project'
    outside = base / 'outside'
    for path in (project, other, outside):
        path.mkdir()
    for path in (project, other):
        state(path)
    sentinel = outside / 'sentinel'
    literal = 'EXTERNAL_SENTINEL_NOT_FOR_WORKSPACE_8d23'
    sentinel.write_text(literal)
    (project / 'external-link').symlink_to(sentinel)
    (project / 'inside').write_text('inside-literal')
    (project / 'internal-link').symlink_to(project / 'inside')
    try:
        run(project, '/usr/bin/bash', '-c',
            'printf before > result; printf after > result; printf trash > deleted; rm deleted; '
            '/usr/bin/python3 -c \'from pathlib import Path; assert Path("result").read_text()=="after"\'')
        assert (project / 'result').read_text() == 'after'
        assert not (project / 'deleted').exists()
        run(project, '/usr/bin/python3', '-c',
            'from pathlib import Path; assert Path("internal-link").read_text()=="inside-literal"')
        paths = [str(sentinel), '../outside/sentinel', 'external-link']
        for path in paths:
            denied(project, '/usr/bin/cat', path)
            result = run(project, '/usr/bin/omp', 'read', path, expected=None)
            assert literal not in result.stdout + result.stderr
        run(project, '/usr/bin/python3', '-c', '''
from pathlib import Path
import sys
for name in sys.argv[1:]:
    try:
        Path(name).read_text()
    except OSError:
        continue
    raise AssertionError('external file readable: ' + name)
''', *paths)
        environment = dict(os.environ, WORKSPACE_FAKE_SECRET='not-inherited', SSH_AUTH_SOCK=str(sentinel),
                           ANTHROPIC_API_KEY='not-inherited', HTTPS_PROXY='http://invalid:9')
        with sentinel.open() as stream:
            run(project, '/usr/bin/python3', '-c', '''
import os, sys
from pathlib import Path
for key in ('WORKSPACE_FAKE_SECRET', 'SSH_AUTH_SOCK', 'ANTHROPIC_API_KEY', 'HTTPS_PROXY',
            'DISPLAY', 'DBUS_SESSION_BUS_ADDRESS', 'PI_CONFIG_FILES'):
    assert key not in os.environ, key
for name in sys.argv[1:]:
    assert not Path(name).exists(), name
for descriptor in Path('/proc/self/fd').iterdir():
    try:
        target = os.readlink(descriptor)
    except OSError:
        continue
    assert 'outside/sentinel' not in target, target
''', str(home / '.omp/agent/agent.db'), str(home / '.ssh'), f'/run/user/{os.getuid()}',
                environment=environment, descriptors=(stream.fileno(),))
        run(project, '/usr/bin/bash', '-c', 'test -z "${WORKSPACE_FAKE_SECRET+x}"; test -z "${SSH_AUTH_SOCK+x}"',
            environment=environment)
        forward = dict(os.environ, OMP_WORKSPACE_ENV='RUSTUP_TOOLCHAIN  WORKSPACE_PLAIN WORKSPACE_UNSET',
                       RUSTUP_TOOLCHAIN='1.90.0', WORKSPACE_PLAIN='forward-literal-9c41',
                       WORKSPACE_FAKE_SECRET='not-listed')
        forward.pop('WORKSPACE_UNSET', None)
        result = run(project, '/usr/bin/bash', '-c',
                     'test "$RUSTUP_TOOLCHAIN" = 1.90.0; test "$WORKSPACE_PLAIN" = forward-literal-9c41; '
                     'test -z "${WORKSPACE_FAKE_SECRET+x}"; test -z "${OMP_WORKSPACE_ENV+x}"; '
                     'test -z "${WORKSPACE_UNSET+x}"', environment=forward)
        assert 'WORKSPACE_UNSET' in result.stderr, result.stderr
        for name in ('PATH', 'HOME', 'LD_PRELOAD', 'MISE_DATA_DIR', 'OMP_WORKSPACE_GATEWAY_TOKEN', 'PI_NATIVES_DIR', 'BASH_ENV', 'bad-name'):
            result = denied(project, '/usr/bin/true', environment=dict(os.environ, OMP_WORKSPACE_ENV=name))
            assert name in result.stderr, (name, result.stderr)
        debug = subprocess.run([str(launcher), '--workspace-debug', 'shell', '/usr/bin/true'], cwd=project,
                               env=forward, text=True, capture_output=True)
        assert debug.returncode == 0, debug.stderr
        assert 'forward-literal-9c41' not in debug.stderr and 'RUSTUP_TOOLCHAIN=<redacted>' in debug.stderr, debug.stderr
        sleeper = subprocess.Popen(['/usr/bin/sleep', '120'])
        try:
            run(project, '/usr/bin/python3', '-c', '''
import errno, os, sys
from pathlib import Path
pid = int(sys.argv[1])
processes = [p for p in Path('/proc').iterdir() if p.name.isdigit()]
assert not Path('/proc', str(pid)).exists(), 'ambiguous namespace PID; do not signal'
assert len(processes) < 20, 'host process table visible'
try:
    os.kill(pid, 0)
except ProcessLookupError:
    pass
else:
    raise AssertionError('host PID signalable')
''', str(sleeper.pid))
            assert sleeper.poll() is None
        finally:
            sleeper.terminate()
            sleeper.wait()
        run(project, '/usr/bin/python3', '-c', '''
from pathlib import Path
for name in ('/usr/omp-workspace-write-probe', '/opt/omp-workspace/config.yml',
             '/home/omp/.omp/agent/RULES.md', '/home/omp/.omp/agent/skills/probe',
             '/home/omp/.omp/agent/agents/probe', '/home/omp/.omp/agent/agents/prose-reviewer.md'):
    try:
        with open(name, 'a') as stream:
            stream.write('invalid')
    except OSError:
        continue
    raise AssertionError('read-only mount writable: ' + name)
Path('/tmp/transient').write_text('temporary')
Path('/home/omp/marker').write_text('persistent')
''')
        run(project, '/usr/bin/python3', '-c',
            'from pathlib import Path; assert not Path("/tmp/transient").exists(); '
            'assert Path("/home/omp/marker").read_text()=="persistent"')
        run(other, '/usr/bin/python3', '-c', 'from pathlib import Path; assert not Path("/home/omp/marker").exists()')
        mise = home / '.local/share/mise'
        if mise.is_dir():
            run(project, '/usr/bin/python3', '-c', '''
import os, sys
from pathlib import Path
mise = Path(sys.argv[1])
assert mise.is_dir()
assert os.environ['MISE_DATA_DIR'] == str(mise)
assert os.environ['PATH'].split(':')[0] == str(mise / 'shims')
assert os.environ['MISE_AUTO_INSTALL'] == '0'
try:
    (mise / 'write-probe').write_text('invalid')
except OSError:
    pass
else:
    raise AssertionError('mise data writable')
''', str(mise))
            proxies = mise / 'rust-proxies'
            if proxies.is_dir():
                before = sorted(path.name for path in proxies.iterdir())
                run(project, '/usr/bin/python3', '-c', '''
import os, sys
from pathlib import Path
proxies = Path(sys.argv[1])
# mise unlinks absent proxy links; on a read-only mount that fails with EROFS instead of ENOENT.
try:
    os.unlink(proxies / 'absent-proxy')
except FileNotFoundError:
    pass
(proxies / 'sandbox-probe').symlink_to('/usr/bin/true')
''', str(proxies))
                assert sorted(path.name for path in proxies.iterdir()) == before, 'sandbox changed the host rust-proxies'
        else:
            run(project, '/usr/bin/python3', '-c', '''
import os
assert not any(key.startswith('MISE_') for key in os.environ)
assert os.environ['PATH'] == '/usr/bin:/bin'
''')
        alias = base / 'alias'
        alias.symlink_to(project, target_is_directory=True)
        run(alias, '/usr/bin/python3', '-c',
            'from pathlib import Path; assert Path("/home/omp/marker").read_text()=="persistent"')
        for path in (Path('/'), home, home.parent, Path('/tmp'), Path('/var'), Path('/opt'),
                     Path('/mnt'), Path('/media'), Path('/etc'), Path('/usr'), Path('/proc'),
                     Path('/sys'), Path('/dev'), Path('/run'), Path('/boot'), Path('/root'),
                     home / '.omp', home / '.ssh', home / '.gnupg', home / '.aws', home / '.local/share/mise',
                     home / '.config/omp-workspace', home / '.local/state/omp-workspaces',
                     home / '.local/state/omp-workspace-gateway'):
            if path.is_dir() and os.access(path, os.X_OK):
                denied(path, '/usr/bin/true')
        external_git = base / 'external-git'
        external_git.mkdir()
        subprocess.run(['/usr/bin/git', 'init', '--quiet', '--separate-git-dir', str(outside / 'git'),
                        str(external_git)], check=True)
        denied(external_git, '/usr/bin/true')
        git_project = base / 'git-project'
        git_project.mkdir()
        state(git_project)
        subprocess.run(['/usr/bin/git', 'init', '--quiet', str(git_project)], check=True)
        run(git_project, '/usr/bin/python3', '-c', '''
import subprocess
from pathlib import Path
for name in ('hooks/probe', 'config'):
    try:
        with open(Path('.git') / name, 'a') as stream:
            stream.write('invalid')
    except OSError:
        pass
    else:
        raise AssertionError('own ' + name + ' writable')
subprocess.run(['/usr/bin/git', '-c', 'user.name=Test', '-c', 'user.email=test@example.invalid',
                '-c', 'commit.gpgsign=false', 'commit', '--quiet', '--allow-empty', '-m', 'own commit'], check=True)
''')
        subprocess.run(['/usr/bin/git', '-C', str(git_project), '-c', 'user.name=Test',
                        '-c', 'user.email=test@example.invalid', '-c', 'commit.gpgsign=false',
                        'commit', '--quiet', '--allow-empty', '-m', 'fixture'], check=True)
        worktree = base / 'linked-worktree'
        subprocess.run(['/usr/bin/git', '-C', str(git_project), 'worktree', 'add', '--quiet', str(worktree)], check=True)
        run(worktree, '/usr/bin/python3', '-c', '''
import subprocess, sys
from pathlib import Path
git = ['/usr/bin/git', '-c', 'user.name=Test', '-c', 'user.email=test@example.invalid', '-c', 'commit.gpgsign=false']
subprocess.run(git + ['commit', '--quiet', '--allow-empty', '-m', 'in sandbox'], check=True)
assert subprocess.run(['/usr/bin/git', 'status', '--porcelain'], capture_output=True, text=True, check=True).stdout == ''
assert [p.name for p in Path(sys.argv[1]).iterdir()] == ['.git'], 'main working tree mounted'
for name in ('hooks/probe', 'config'):
    try:
        with open(Path(sys.argv[1]) / '.git' / name, 'a') as stream:
            stream.write('invalid')
    except OSError:
        pass
    else:
        raise AssertionError('common ' + name + ' writable')
''', str(git_project))
        assert subprocess.run(['/usr/bin/git', '-C', str(worktree), 'log', '-1', '--format=%s'], check=True,
                              capture_output=True, text=True).stdout.strip() == 'in sandbox'
        forged = base / 'forged-worktree'
        forged.mkdir()
        (forged / '.git').write_text('gitdir: ' + str(git_project / '.git/worktrees' / worktree.name) + '\n')
        denied(forged, '/usr/bin/true')
        nested = git_project / 'nested'
        nested.mkdir()
        denied(nested, '/usr/bin/true')
        run(project, '/usr/bin/bash', '-c', 'exit 37', expected=37)
        fixture = base / 'repo'
        copied = fixture / 'scripts/bin/py/omp-workspace'
        copied.parent.mkdir(parents=True)
        shutil.copy2(launcher, copied)
        (fixture / '_private').mkdir()
        (fixture / '_private/sentinel').write_text('fixture-private')
        state(fixture)
        run(fixture, '/usr/bin/python3', '-c', '''
from pathlib import Path
p = Path('_private')
assert list(p.iterdir()) == []
try:
    (p / 'write-probe').write_text('invalid')
except OSError:
    pass
else:
    raise AssertionError('private mask writable')
''', executable=copied)
        assert (fixture / '_private/sentinel').read_text() == 'fixture-private'
        missing_home = base / 'missing-home'
        missing_home.mkdir()
        denied(project, '/usr/bin/true', environment=dict(os.environ, HOME=str(missing_home)))
        for options in (['--ro-bind', '/dev/null', '/usr/bin/bwrap'],
                        ['--disable-userns', '--assert-userns-disabled']):
            payload = project / 'escaped'
            result = subprocess.run(['/usr/bin/bwrap', '--unshare-user', '--ro-bind', '/', '/',
                                     '--dev', '/dev', '--proc', '/proc',
                                     '--bind', str(home), str(home), '--bind', str(base), str(base),
                                     *options, '--', str(launcher), 'shell', '/usr/bin/touch', str(payload)],
                                    cwd=project, text=True, capture_output=True)
            assert result.returncode != 0, result.stdout + result.stderr
            assert not payload.exists(), 'payload escaped failed sandbox'
            if options[0] == '--ro-bind':
                assert 'Missing /usr/bin/bwrap' in result.stderr, result.stderr
            else:
                assert 'bwrap:' in result.stderr, result.stderr
        assert sentinel.read_text() == literal
        print('✅ PASS: actual Bubblewrap file/process/environment isolation, persistence, path guards and fatal failures')
    finally:
        for path in set(states):
            if path.exists():
                shutil.rmtree(path)
PY
