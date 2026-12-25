#!/usr/bin/env python3
"""Drives a real interactive zsh in a pseudo-terminal, like a person at a keyboard.

    tests/shell-pty.py <os-symbol>

Checks what only a terminal can show: ~/.zshrc loads without errors, the
starship prompt from starship.toml (with this OS's <os-symbol>) is drawn, Tab
completes a path, a command typed earlier is offered back as an
autosuggestion, mouse modes a program left on are off at the next prompt, and
a blank line separates prompts but is not above the first one, or above the one
after `clear` or Ctrl+L. Run by tests/verify-zsh.sh.
"""
import fcntl
import os
import pty
import re
import select
import struct
import sys
import termios
import time

ANSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b[()][A-Z0-9]|\x1b[=>]")


ROWS, COLUMNS = 40, 120
CSI_OR_CHAR = re.compile(
    r"\x1b\[([0-9;?<>=]*)[ -/]*([@-~])"  # CSI
    r"|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)"  # OSC: titles, prompt marks
    r"|\x1b[()][A-Z0-9]|\x1b.|(.)",
    re.S,
)


def screen_lines(out):
    """The lines a terminal would show after `out`, trailing blank ones dropped.

    Knows only what zsh and `clear` use here: CR, LF, backspace, cursor moves,
    erase, and wrapping at the last column.
    """
    screen = [[" "] * COLUMNS for _ in range(ROWS)]
    row = col = 0

    def line_feed():
        nonlocal row
        if row < ROWS - 1:
            row += 1
        else:
            screen.pop(0)
            screen.append([" "] * COLUMNS)

    for match in CSI_OR_CHAR.finditer(out):
        params, final, char = match.groups()
        if char == "\r":
            col = 0
        elif char == "\n":
            line_feed()
        elif char == "\b":
            col = max(col - 1, 0)
        elif char is not None and char >= " ":
            if col >= COLUMNS:
                col = 0
                line_feed()
            screen[row][col] = char
            col += 1
        elif final and not params.startswith(("?", "<", ">", "=")):
            numbers = [int(n or 0) for n in params.split(";")]
            count = numbers[0] or 1
            if final == "A":
                row = max(row - count, 0)
            elif final == "B":
                row = min(row + count, ROWS - 1)
            elif final == "C":
                col = min(col + count, COLUMNS - 1)
            elif final == "D":
                col = max(col - count, 0)
            elif final == "H":
                row = min(count, ROWS) - 1
                col = min((numbers[1:] or [1])[0] or 1, COLUMNS) - 1
            elif final == "K" and numbers[0] == 0:
                screen[row][col:] = [" "] * (COLUMNS - col)
            elif final == "J":
                if numbers[0] == 0:
                    screen[row][col:] = [" "] * (COLUMNS - col)
                    screen[row + 1 :] = [[" "] * COLUMNS for _ in range(row + 1, ROWS)]
                elif numbers[0] == 2:
                    screen = [[" "] * COLUMNS for _ in range(ROWS)]
    lines = ["".join(line).rstrip() for line in screen]
    while lines and not lines[-1]:
        lines.pop()
    return lines


def read_for(fd, seconds):
    """Collect output until the terminal has been quiet for `seconds`."""
    out = b""
    while True:
        ready, _, _ = select.select([fd], [], [], seconds)
        if not ready:
            return out.decode("utf-8", "replace")
        try:
            chunk = os.read(fd, 65536)
        except OSError:
            return out.decode("utf-8", "replace")
        if not chunk:
            return out.decode("utf-8", "replace")
        out += chunk


# Mouse and focus reporting modes ~/.zshrc switches off before each prompt.
LEFTOVER_MODES = ("1000", "1002", "1003", "1005", "1006", "1015", "1004")


def mode_states(out):
    """The last state of each DEC private mode set or reset in `out`."""
    states = {}
    for params, state in re.findall(r"\x1b\[\?([0-9;]+)([hl])", out):
        states.update(dict.fromkeys(params.split(";"), state))
    return states


def main():
    os_symbol = sys.argv[1]
    argv = ["zsh", "-i"]
    env = dict(os.environ, TERM="xterm-256color", LANG="C.UTF-8")
    pid, fd = pty.fork()
    if pid == 0:
        # A real terminal has a size, before the shell starts.
        fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", ROWS, COLUMNS, 0, 0))
        os.chdir(os.path.expanduser("~"))
        os.execvpe(argv[0], argv, env)

    failures = 0

    def check(ok, msg, detail=""):
        nonlocal failures
        print(("ok   " if ok else "FAIL ") + msg)
        if not ok:
            failures += 1
            if detail:
                print("     " + detail.replace("\n", "\n     "), file=sys.stderr)

    drawn = read_for(fd, 4.0)
    startup = ANSI.sub("", drawn)
    check(os_symbol in startup, "starship prompt is drawn at startup", repr(startup))
    check(
        not re.search(r"(error|can't|not found|no such)", startup, re.I),
        "zsh starts with no errors",
        startup,
    )

    # The prompt is two lines: the OS logo and directory, then the character.
    def is_prompt(lines):
        return len(lines) == 2 and os_symbol in lines[0] and lines[1].startswith("\u276f")

    first = screen_lines(drawn)
    check(is_prompt(first), "nothing but the prompt at the top of a new shell", repr(first))

    os.write(fd, b"\r")
    drawn += read_for(fd, 1.5)
    second = screen_lines(drawn)
    check(
        second[:2] == first and second[2:3] == [""] and is_prompt(second[3:]),
        "one blank line before the second prompt",
        repr(second),
    )

    # Output with no final newline must neither be drawn over nor eat the gap.
    os.write(fd, b"printf unfinished\r")
    drawn += read_for(fd, 1.5)
    lines = screen_lines(drawn)
    check(
        lines[-4:-2] == ["unfinished%", ""] and is_prompt(lines[-2:]),
        "one blank line after output without a final newline",
        repr(lines),
    )

    for keys, name in ((b"\x0c", "Ctrl+L"), (b"clear\r", "clear")):
        os.write(fd, keys)
        drawn += read_for(fd, 1.5)
        lines = screen_lines(drawn)
        check(is_prompt(lines), f"no blank line at the top after {name}", repr(lines))
        os.write(fd, b"\r")
        drawn += read_for(fd, 1.5)
        lines = screen_lines(drawn)
        check(
            len(lines) == 5 and lines[2] == "" and is_prompt(lines[3:]),
            f"the blank line is back at the prompt after that ({name})",
            repr(lines),
        )

    # Tab completion.
    os.write(fd, b"ls /et\t")
    completed = ANSI.sub("", read_for(fd, 1.5))
    check("/etc/" in completed or completed.rstrip().endswith("c/"), "Tab completes /et to /etc/", repr(completed))
    os.write(fd, b"\x03")  # Ctrl+C clears the line
    read_for(fd, 0.5)

    # Autosuggestion: run a command, then start typing it again.
    os.write(fd, b"echo suggest_me_please\r")
    read_for(fd, 1.0)
    os.write(fd, b"echo suggest_m")
    typed = ANSI.sub("", read_for(fd, 1.5))
    check("e_please" in typed, "autosuggestion offers the earlier command", repr(typed))

    os.write(fd, b"\x03")
    read_for(fd, 0.5)

    # A program that dies without cleaning up (a dropped SSH session) leaves
    # mouse reporting on. zsh's own bracketed paste (2004) must stay on.
    modes = ";".join(LEFTOVER_MODES)
    os.write(fd, f"printf '\\e[?{modes}h'\r".encode())
    states = mode_states(read_for(fd, 1.5))
    still_on = [mode for mode in LEFTOVER_MODES if states.get(mode) != "l"]
    check(not still_on, "leftover mouse modes are off at the next prompt", f"still on: {still_on}")
    check(states.get("2004") == "h", "bracketed paste stays on at the prompt", repr(states))

    os.write(fd, b"exit\r")
    read_for(fd, 0.5)
    # Never hang CI on a shell that will not exit.
    deadline = time.time() + 3
    while time.time() < deadline and os.waitpid(pid, os.WNOHANG) == (0, 0):
        time.sleep(0.1)
    else:
        try:
            os.kill(pid, 9)
            os.waitpid(pid, 0)
        except (ProcessLookupError, ChildProcessError):
            pass
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
