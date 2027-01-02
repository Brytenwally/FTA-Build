#!/usr/bin/env python3
"""Adapts a checkout of mod-dungeon-clear to From The Ashes. Usage: prepare-dungeon-clear.py <module folder>

The module itself is not forked: these few lines are changed in the build's copy only. Stops the build when a
line is not there exactly once, so a new version of the module cannot lose a change unnoticed.
"""
import pathlib
import sys

SRC = 'src/Ai/Dungeon/DungeonClear/'
CHANGES = [
    # The bot pool of mod-playerbots-COAFTA fills Dungeon Finder queues: this module's own fill, on by itself
    # below 5 players, stays off unless the config asks for it.
    (SRC + 'Settings/DcSettingsRegistry.h',
     '{ "DungeonQueueFill.MaxHumansOnline", DcType::UInt,   5,',
     '{ "DungeonQueueFill.MaxHumansOnline", DcType::UInt,   0,'),
    ('conf/mod_dungeon_clear.conf.dist',
     '\nDungeonClear.DungeonQueueFill.MaxHumansOnline = 5\n',
     '\n# From The Ashes: 0, the bot pool (AiPlayerbot.BotPool.*) fills the Dungeon Finder.\n'
     'DungeonClear.DungeonQueueFill.MaxHumansOnline = 0\n'),
    # Karazhan's chess: FTA's first choice is a solo mode where the pieces play themselves, the second one is the
    # game the bots know how to play. "Restart" is still the only choice of its menu.
    (SRC + 'Overrides/KarazhanChessDriver.cpp',
     'DungeonEventExecutor::SelectGossip(leader, h.echo, 0);',
     'DungeonEventExecutor::SelectGossip(leader, h.echo, act == Act::StartGame ? 1 : 0);'),
]


def main():
    root = pathlib.Path(sys.argv[1])
    for name, old, new in CHANGES:
        path = root / name
        raw = path.read_bytes().decode('utf-8')
        text = raw.replace('\r\n', '\n')
        if text.count(old) != 1:
            sys.exit(f'{name}: expected this text once, found it {text.count(old)} times:\n{old.strip()}')
        text = text.replace(old, new)
        path.write_bytes((text.replace('\n', '\r\n') if '\r\n' in raw else text).encode('utf-8'))
        print('changed', name)


if __name__ == '__main__':
    main()
