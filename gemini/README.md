# Gemini/Antigravity Configuration Sync

Synchronizes Gemini and Antigravity configuration files using jq for safe JSON updates.

## Quick Start

```bash
./sync-config.sh
```

This script:
- Backs up existing configs with `.BACKUP` suffix
- Validates all JSON files
- Verifies configuration integrity
- Merges configs using jq (not text replacement)

## Files

| File | Purpose |
|------|---------|
| `config.json` | Main Gemini/Antigravity settings |
| `mcp_config.json` | MCP server definitions |
| `sync-config.sh` | Sync and verification script |

## Locations

| Config | Location |
|--------|----------|
| Source | `config.json` and `mcp_config.json` |
| Target | `$HOME/.gemini/config/` |
| Backups | `$HOME/.gemini/config/*.BACKUP` |

## Requirements

- **bash**
- **jq** - Install: `brew install jq` (macOS) or `apt-get install jq` (Linux)

## How It Works

The script uses jq's merge operator for safe updates:

```bash
jq -s '.[0] * .[1]' target.json source.json
```

This preserves existing fields in target and overrides with source values.
