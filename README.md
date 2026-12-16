# Symphony

A native Zsh library for observing and inspecting macOS connectivity activity and hardware. Symphony uses built-in macOS tools and emits newline-delimited JSON (NDJSON) for pipelines and automation.

## Commands

- **`symphony`** — stream selected Apple connectivity log events as NDJSON.
- **`conductor`** — filter the live event stream by subsystem, process, message, layer, ecosystem category, or recursion depth.
- **`ecosystem`** — inventory hardware and nearby-device observations gathered from macOS system reports, I/O Registry data, and recent Continuity logs.

These commands observe what macOS exposes. They do not imply that every discovered device is currently connected, paired, trusted, or available for every operation.

## Installation

```zsh
git clone https://github.com/zonagreentea/symphony.git ~/symphony
echo 'source ~/symphony/symphony.plugin.zsh' >> ~/.zshrc
source ~/.zshrc
```

## Usage

```zsh
symphony --help
symphony 5
symphony pre
symphony post
symphony wrap <command...>

conductor --help
conductor layer=bt 10
conductor daemon=rapportd --dur=10
conductor --fmt=compact --level=debug

ecosystem
```

The default event and inventory output is NDJSON: one JSON object per line, suitable for tools such as `jq`. `ecosystem` uses explicit observation states: `local` for the host Mac, `connected` for peripherals reported as attached or actively connected, `detected` for hardware reported by system inventory, and `nearby` for devices observed in recent Continuity logs. These states describe the source evidence; they are not interchangeable. `conductor --fmt=compact` is intended for interactive reading.

## Compatibility

Symphony currently targets macOS and relies on built-in command-line interfaces such as `log`, `system_profiler`, `ioreg`, and `ifconfig`. Available observations vary by macOS release, hardware, permissions, and the APIs Apple exposes. A device appearing in an inventory is not proof of an active or authorized connection.

## Design principles

- Prefer native, documented macOS interfaces.
- Report observed state without overstating connection or authorization.
- Keep command output predictable and composable.
- Avoid changing the user's shell environment beyond defining Symphony commands and optional completions.
- Add capabilities only when they improve compatibility or usability without unnecessary complexity.
