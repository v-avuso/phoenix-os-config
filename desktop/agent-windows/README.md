# Agent windows

Windows that a coding agent opens go to workspace 5, the last one of the first monitor. They
take no focus and resize nothing elsewhere, whichever project the agent works in. The user
looks there when an agent has prepared something.

**Recognised without a wrapper:** Claude Code and Codex set a variable such as `AI_AGENT` for
every command they run, and all programs started from it inherit it. The compositor reads it
from the window's process.

- **Started another way:** `systemd-run --user` and `hyprctl` do not pass the variable on. Add
  `-E AI_AGENT` or put `env AI_AGENT=1` before the command.
- **Program already open:** if the user's Firefox runs, a new window belongs to its process and
  opens like the user's own. Agents use a separate profile.
- **Moved windows:** later dialogs of a program stay with a window the user moved elsewhere.
- **Same program at the same moment:** while an agent's window is opening, usually a fraction of
  a second, a window of the user with the same class also goes to workspace 5.

Agents close their own windows; nothing here closes any.

`tests/run desktop/agent-windows` checks the logic with a simulated compositor. Placement and
focus need the [invisible desktop](../.claude/skills/invisible-desktop/SKILL.md).
