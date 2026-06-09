# subconverter-script

A small macOS shell project for converting a local `clash.yaml` file into other common proxy client formats with `subconverter`.

## Features

- Auto-downloads the correct macOS `subconverter` runtime on first run
- Accepts custom input and output paths
- Supports common target formats such as `surge4`, `quanx`, `loon`, `ss`, and `v2ray`
- Provides clear error messages for invalid parameters or failed conversion
- Runs in offline generate mode, without requiring a long-running local server

## Files

- `convert_clash_with_subconverter.sh`: main executable script
- `examples/sample-clash.yaml`: minimal example input file

## Quick Start

```bash
chmod +x ./convert_clash_with_subconverter.sh
./convert_clash_with_subconverter.sh \
  --input '/path/to/clash.yaml' \
  --output '/path/to/output.conf' \
  --target surge4
```

Example:

```bash
./convert_clash_with_subconverter.sh \
  --input '/Users/bytedance/Downloads/04-23-225837 TAG.yaml' \
  --output '/Users/bytedance/Downloads/04-23-225837 TAG-surge4.conf' \
  --target surge4
```

## Common Targets

- `surge4`
- `surge3`
- `surge2`
- `quanx`
- `quan`
- `loon`
- `clash`
- `ss`
- `sssub`
- `v2ray`

Use the following command to print the full supported target list:

```bash
./convert_clash_with_subconverter.sh --list-targets
```

## Export Modes

- `full`: generate a standalone config using subconverter templates
- `list`: export node-list style output for client import workflows

Example:

```bash
./convert_clash_with_subconverter.sh \
  --input '/path/to/clash.yaml' \
  --output '/path/to/output.txt' \
  --target quanx \
  --mode list
```

## Notes

- The runtime is cached under `~/Library/Application Support/subconverter-cli/runtime`
- The script is intended for macOS
- Paths containing spaces should be wrapped in quotes
