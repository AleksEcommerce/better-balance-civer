#!/usr/bin/env python3
"""Local Civ VI log preservation and passive FireTuner output capture (macOS)."""
import argparse
import datetime as dt
import fcntl
import json
import os
from pathlib import Path
import shutil
import socket
import struct
import subprocess
import threading
import time

GAME = Path.home() / "Library/Application Support/Sid Meier's Civilization VI/Firaxis Games/Sid Meier's Civilization VI"
REPORTS = Path.home() / "Library/Logs/DiagnosticReports"
OUTPUT = Path.home() / "Library/Logs/BetterBalanceCiverDiagnostics"
MOD = Path(__file__).resolve().parents[1]


def now():
    return dt.datetime.now().astimezone().isoformat()


def append(root, name, data):
    root.mkdir(parents=True, exist_ok=True)
    path = root / name
    # Bound the continuously collected console logs, not the crash archives.
    if path.exists() and path.stat().st_size > 10 * 1024 * 1024:
        for i in range(3, 0, -1):
            old = root / (name + ('.' + str(i - 1) if i > 1 else ''))
            if old.exists():
                old.replace(root / (name + '.' + str(i)))
    with path.open('a') as f:
        f.write(json.dumps({'time': now(), **data}, ensure_ascii=False) + '\n')


def processes():
    p = subprocess.run(['/usr/bin/pgrep', '-x', 'Civ6_Exe_Child'], capture_output=True, text=True)
    if p.returncode not in (0, 1):
        raise RuntimeError('Cannot read game process list: ' + p.stderr)
    return sorted(int(x) for x in p.stdout.split())


def copy_file(src, dst, errors):
    try:
        if src.is_file():
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
    except OSError as e:
        errors.append(str(src) + ': ' + str(e))


def snapshot(root, game, reason, pids=None):
    stamp = dt.datetime.now().strftime('%Y%m%d-%H%M%S-%f')
    dest = root / 'archives' / stamp
    dest.mkdir(parents=True)
    errors = []
    for src in (game / 'Logs').glob('*'):
        copy_file(src, dest / 'Logs' / src.name, errors)
    for name in ['AppOptions.txt', 'UserOptions.txt']:
        copy_file(game / name, dest / name, errors)
    copy_file(MOD / 'BetterBalance.modinfo', dest / 'BetterBalance.modinfo', errors)
    # Preserve currently captured Lua output separately from native game logs.
    for src in root.glob('firetuner.jsonl*'):
        copy_file(src, dest / src.name, errors)
    git = {}
    for label, args in [('commit', ['rev-parse', 'HEAD']), ('status', ['status', '--short'])]:
        p = subprocess.run(['/usr/bin/git', '-C', str(MOD)] + args, capture_output=True, text=True)
        git[label] = p.stdout.strip()
    metadata = {'captured_at': now(), 'reason': reason, 'pids': pids or [],
                'git': git, 'copy_errors': errors,
                'note': 'Process exit may be a normal quit; an attached crash report confirms a crash.'}
    (dest / 'manifest.json').write_text(json.dumps(metadata, ensure_ascii=False, indent=2))
    append(root, 'watcher.jsonl', {'event': 'snapshot', 'path': str(dest), 'reason': reason})
    return dest


class Watcher:
    def __init__(self, root=OUTPUT, game=GAME, reports=REPORTS):
        self.root, self.game, self.reports = root, game, reports
        root.mkdir(parents=True, exist_ok=True)
        self.state_path = root / 'state.json'
        if self.state_path.exists():
            self.state = json.loads(self.state_path.read_text())
        else:
            # Do not mislabel pre-installation crash reports as new crashes.
            self.state = {'seen': [f.name for f in reports.glob('Civ6*.ips')],
                          'pids': [], 'pending': []}

    def save(self):
        tmp = self.state_path.with_suffix('.tmp')
        tmp.write_text(json.dumps(self.state))
        tmp.replace(self.state_path)

    def tick(self, active=None):
        active = processes() if active is None else active
        ended = sorted(set(self.state['pids']) - set(active))
        if ended:
            path = snapshot(self.root, self.game, 'game_process_ended', ended)
            self.state['pending'].append({'path': str(path), 'pids': ended, 'time': time.time()})
        self.state['pids'] = active
        self.state['pending'] = [p for p in self.state['pending'] if time.time() - p['time'] < 1800]
        for report in sorted(self.reports.glob('Civ6*.ips')):
            if report.name in self.state['seen']:
                continue
            try:
                doc = json.loads(report.read_text().split('\n', 1)[1])
                pid = doc.get('pid')
                match = next((p for p in reversed(self.state['pending']) if pid in p['pids']), None)
                dest = Path(match['path']) if match else snapshot(self.root, self.game, 'new_crash_report', [pid] if pid else [])
                shutil.copy2(report, dest / report.name)
                self.state['seen'].append(report.name)
                append(self.root, 'watcher.jsonl', {'event': 'crash_report', 'report': report.name, 'archive': str(dest)})
            except (OSError, ValueError, IndexError) as e:
                append(self.root, 'watcher.jsonl', {'event': 'report_retry', 'error': str(e)})
        self.save()


class Tuner:
    def __init__(self, timeout=1):
        self.sock = socket.create_connection(('127.0.0.1', 4318), timeout=timeout)
        self.sock.settimeout(timeout)
        self.buf = b''

    def send(self, tag, message):
        data = message.encode() + b'\0'
        self.sock.sendall(struct.pack('<II', len(data), tag) + data)

    def frame(self):
        while len(self.buf) < 8:
            self.receive()
        length, tag = struct.unpack('<II', self.buf[:8])
        if length > 16 * 1024 * 1024:
            raise ValueError('Unexpected FireTuner frame size')
        while len(self.buf) < length + 8:
            self.receive()
        payload, self.buf = self.buf[8:8 + length], self.buf[8 + length:]
        return tag, payload

    def receive(self):
        data = self.sock.recv(65536)
        if not data:
            raise ConnectionError('FireTuner disconnected')
        self.buf += data

    def handshake(self):
        self.send(4, 'APP:BBC-Diagnostics')
        self.send(4, 'LSQ:')
        states = {}
        for _ in range(16):
            tag, data = self.frame()
            parts = [p for p in data.split(b'\0') if p]
            if tag == 4 and parts and parts[0].isdigit():
                states = {parts[i + 1].decode(errors='replace'): int(parts[i]) for i in range(0, len(parts) - 1, 2)}
                if states:
                    return states
        return states


def tuner_watch(root):
    previous = None
    while True:
        t = None
        try:
            t = Tuner()
            states = t.handshake()
            if not states:
                raise ConnectionError('No Lua contexts yet')
            append(root, 'firetuner.jsonl', {'event': 'connected', 'states': states})
            (root / 'tuner-status.json').write_text(json.dumps({'time': now(), 'connected': True, 'states': states}))
            previous = 'connected'
            while True:
                try:
                    tag, data = t.frame()
                    if tag == 0xffffffff:
                        parts = data.split(b'\0')
                        append(root, 'firetuner.jsonl', {'event': 'lua_output', 'channel': parts[0].decode(errors='replace'),
                               'text': (parts[1] if len(parts) > 1 else data).decode(errors='replace')})
                except socket.timeout:
                    continue
        except Exception as e:
            error = str(e)
            (root / 'tuner-status.json').write_text(json.dumps({'time': now(), 'connected': False, 'error': error}))
            if previous != error:
                append(root, 'firetuner.jsonl', {'event': 'unavailable', 'error': error})
                previous = error
        finally:
            if t:
                t.sock.close()
        time.sleep(10)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=['watch', 'snapshot', 'status', 'probe'])
    args = parser.parse_args()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    if args.command == 'snapshot':
        print(snapshot(OUTPUT, GAME, 'manual_verification', processes()))
    elif args.command == 'status':
        for name in ['state.json', 'tuner-status.json']:
            p = OUTPUT / name
            print(name, p.read_text() if p.exists() else 'not started')
    elif args.command == 'probe':
        t = Tuner(timeout=3)
        try:
            states = t.handshake()
            print(json.dumps(states, ensure_ascii=False, indent=2))
            state = next((states[k] for k in ['GameCore_Tuner', 'InGame', 'Main State'] if k in states), None)
            if state is None:
                raise RuntimeError('No gameplay context; load a game first')
            t.send(3, 'CMD:' + str(state) + ':print("BBC_DIAG_READ_ONLY_OK", Game and Game.GetCurrentGameTurn and Game.GetCurrentGameTurn())')
            for _ in range(64):
                tag, data = t.frame()
                if tag == 0xffffffff:
                    print(data.decode(errors='replace').replace('\0', ' '))
                    if b'BBC_DIAG_READ_ONLY_OK' in data:
                        return
            raise RuntimeError('No read-only probe response')
        finally:
            t.sock.close()
    else:
        lock = (OUTPUT / 'watcher.lock').open('w')
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        watcher = Watcher()
        watcher.tick()
        threading.Thread(target=tuner_watch, args=(OUTPUT,), daemon=True).start()
        append(OUTPUT, 'watcher.jsonl', {'event': 'started', 'pid': os.getpid()})
        while True:
            try:
                watcher.tick()
            except Exception as e:
                append(OUTPUT, 'watcher.jsonl', {'event': 'error', 'error': str(e)})
            time.sleep(2)


if __name__ == '__main__':
    main()
