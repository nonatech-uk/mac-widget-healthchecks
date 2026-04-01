# Healthchecks SwiftBar Plugin

A [SwiftBar](https://github.com/swiftbar/SwiftBar) menu bar plugin for monitoring one or more self-hosted [Healthchecks](https://healthchecks.io) instances.

## Features

- **Green/red indicator** in the menu bar with failure count
- **Failure view** — failing checks grouped by instance and project, each linking to the relevant project checks page (or direct check detail page when using read-write API keys)
- **Healthy view** — browse instances and projects with check counts, click to open in browser
- **Multiple instances** — monitor several Healthchecks servers from a single widget
- **Caching** — avoids redundant API calls between SwiftBar refresh cycles

## Requirements

- macOS
- [SwiftBar](https://github.com/swiftbar/SwiftBar)
- `jq` — `brew install jq`

## Installation

1. Clone this repo:
   ```bash
   git clone <repo-url> ~/Code/mac-widget-healthchecks
   ```

2. Copy the example config and fill in your API keys:
   ```bash
   cp config.example.json config.json
   ```

3. Symlink the plugin into your SwiftBar plugins directory:
   ```bash
   ln -sf ~/Code/mac-widget-healthchecks/healthchecks.30s.sh /path/to/swiftbar-plugins/healthchecks.30s.sh
   ```

4. SwiftBar will pick up the plugin automatically. The `30s` in the filename sets a 30-second refresh interval.

## Configuration

Edit `config.json` (see `config.example.json` for the structure):

```json
{
  "instances": [
    {
      "name": "Display Name",
      "url": "https://healthchecks.example.com",
      "projects": [
        {
          "name": "Project Name",
          "key": "hcr_your_api_key_here",
          "slug": "project-uuid-from-url"
        }
      ]
    }
  ]
}
```

| Field | Description |
|-------|-------------|
| `name` | Display name for the instance or project in the menu |
| `url` | Base URL of the Healthchecks instance |
| `key` | Project API key (read-only or read-write) |
| `slug` | Project UUID from the URL: `https://hc.example.com/projects/<slug>/checks/` |

### API key types

- **Read-only keys** (`hcr_...`): Failing checks link to the project checks page.
- **Read-write keys**: Failing checks link directly to the individual check detail page.

The `slug` field is required for project-level navigation. Find it in the URL when viewing a project's checks page.

## How it works

The plugin queries `/api/v1/checks/` for each configured project, caches responses for 25 seconds, and outputs SwiftBar-formatted text. Checks with status `down` or `grace` are treated as failures.
