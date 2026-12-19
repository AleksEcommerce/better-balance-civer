#!/usr/bin/env python3
"""Local Civ VI log preservation and passive FireTuner output capture (macOS)."""
import argparse
import datetime as dt
import fcntl
import json
import os
import re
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
            states = decode_states(tag, data)
            if states:
                return states
        return states


def decode_states(tag, data):
    parts = [p for p in data.split(b'\0') if p]
    if tag != 4 or not parts or len(parts) % 2 or not all(p.isdigit() for p in parts[::2]):
        return {}
    return {parts[i + 1].decode(errors='replace'): int(parts[i]) for i in range(0, len(parts), 2)}


def record_mode(root, text):
    match = re.search(r'OnChangeMPLobbyMode:\s*([A-Z_]+)', text)
    if match:
        mode = {'time': now(), 'mode': match.group(1), 'pids': processes(), 'source': text}
        (root / 'session-mode.json').write_text(json.dumps(mode))
        append(root, 'watcher.jsonl', {'event': 'session_mode', **mode})


def tuner_status(root, connected, states=None, error=None):
    active = processes()
    mode_path = root / 'session-mode.json'
    try:
        mode = json.loads(mode_path.read_text()) if mode_path.exists() else {}
    except (OSError, ValueError):
        mode = {}
    if not set(mode.get('pids', [])) & set(active):
        mode = {}
    gameplay = bool(states and any(k in states for k in ['GameCore_Tuner', 'InGame']))
    reason = ('gameplay_available' if gameplay else 'menu_only') if connected else 'connection_unavailable'
    if not active:
        reason = 'game_not_running'
    elif not connected and mode.get('mode') in ['HOTSEAT', 'STANDARD_INTERNET', 'STANDARD_LAN', 'PLAY_BY_CLOUD']:
        reason = 'multiplayer_tuner_disabled_by_game'
    status = {'time': now(), 'connected': connected, 'gameplay_context_available': gameplay,
              'reason': reason, 'game_pids': active, 'session_mode': mode.get('mode'),
              'states': states or {}, 'error': error}
    (root / 'tuner-status.json').write_text(json.dumps(status))
    return status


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
            tuner_status(root, True, states)
            previous = 'connected'
            last_refresh = time.monotonic()
            while True:
                try:
                    # The engine recreates Lua contexts during loading. Refresh
                    # their IDs, and never label a menu-only connection as gameplay.
                    if time.monotonic() - last_refresh > 15:
                        t.send(4, 'LSQ:')
                        last_refresh = time.monotonic()
                    tag, data = t.frame()
                    refreshed = decode_states(tag, data)
                    if refreshed:
                        if refreshed != states:
                            append(root, 'firetuner.jsonl', {'event': 'contexts_changed', 'states': refreshed})
                        states = refreshed
                        tuner_status(root, True, states)
                    if tag == 0xffffffff:
                        parts = data.split(b'\0')
                        text = (parts[1] if len(parts) > 1 else data).decode(errors='replace')
                        record_mode(root, text)
                        append(root, 'firetuner.jsonl', {'event': 'lua_output', 'channel': parts[0].decode(errors='replace'),
                               'text': text})
                except socket.timeout:
                    continue
        except Exception as e:
            error = str(e)
            status = tuner_status(root, False, error=error)
            key = (status['reason'], error)
            if previous != key:
                append(root, 'firetuner.jsonl', {'event': 'unavailable', 'error': error, 'reason': status['reason'], 'session_mode': status['session_mode']})
                previous = key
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
            state = next((states[k] for k in ['GameCore_Tuner', 'InGame'] if k in states), None)
            if state is None:
                raise RuntimeError('No gameplay context; load a game first')
            t.send(3, 'CMD:' + str(state) + ':if Game and Game.GetCurrentGameTurn then print("BBC_DIAG_READ_ONLY_OK", Game.GetCurrentGameTurn()) else print("BBC_DIAG_NO_GAMEPLAY") end')
            for _ in range(64):
                tag, data = t.frame()
                if tag == 0xffffffff:
                    print(data.decode(errors='replace').replace('\0', ' '))
                    if re.search(rb'BBC_DIAG_READ_ONLY_OK\s+\d+', data):
                        return
                    if b'BBC_DIAG_NO_GAMEPLAY' in data:
                        raise RuntimeError('Lua context exists but no game turn is available')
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
