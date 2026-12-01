# envy

`envy` is a portable, stateful developer-environment manager built around
Chezmoi and Mise. It selects features once, converges them repeatedly, verifies
drift, diagnoses focused areas, and conservatively removes only state it owns.

## Requirements

- Bash 3.2 or newer
- Python 3.9 or newer
- Git and standard Unix command-line tools
- Chezmoi and Mise on Linux; macOS can install them through an existing
  Homebrew installation
- zsh and tmux for the recommended terminal preset; the terminal feature
  installs them itself through Homebrew on macOS or the first native Linux
  package manager (apt, dnf, pacman, or apk) via `mise bootstrap packages`
  and the installer-only `bootstrap-packages.toml`

Android SDKs, agent CLIs, and terminal applications remain externally supplied.
envy does not redistribute them.

## Install

```bash
./bin/envy install --preset recommended
```

Interactive installation selects recommended and optional features. For
automation, choose `--preset core|recommended` or use `--yes`.

```bash
envy install --reconfigure

# Add specific optional features noninteractively (repeatable or comma-separated).
envy install --reconfigure --enable remote-development --yes
envy upgrade
envy upgrade --only chezmoi,mise
envy status
envy verify
envy doctor tmux-persistence --verbose
envy uninstall --yes
```

`core` and `recommended` are selection presets. They are not environment
profiles and do not change feature implementations.

`install --enable` adds explicit features after applying the preset and also
selects their transitive dependencies. Unknown or out-of-scope names fail
before installation state is written. On an existing installation, combine it
with `--reconfigure`; current explicit selections are retained.

## Explicit bundles

One or more trusted bundles can add features, managed-file source trees,
agent-asset manifests, settings, and environment facts:

```bash
envy --bundle /path/to/team-bundle install --preset recommended
```

Bundles are never discovered automatically. Their IDs, versions, paths, hashes,
feature origins, and order are stored in state. Subsequent launcher invocations
reuse those recorded paths. Duplicate feature IDs, resource paths, environment
values, or recommended selections fail before any handler runs.

Use the lifecycle commands to change that persisted set:

```bash
envy bundle detach team-tools
envy bundle attach /path/to/team-bundle
```

Detach runs enabled bundle removal handlers in reverse dependency order without
purging user data. It journals each phase, so repeating the command resumes an
interrupted operation and detaching an already detached bundle is a no-op.
The journal pins the composed manifests and referenced package content; source
changes during an interrupted operation must be restored before resuming (or
explicitly abandoned with `bundle forget`).
`envy bundle detach ID --abort` reconverges the original bundle features before
the manifest commit point; after that point, attach is the reversal. Attach
restores the bundle's prior order and enabled feature selections. Both commands
reconcile only surviving features that were current before the bundle change
and became drifted because of it; unrelated pre-existing drift is left alone.

While a lifecycle transaction is pending, status, verify, and doctor remain
available, but other mutating commands refuse to run. `--dry-run` prints a plan
without writing state. `envy bundle forget ID` is a separate unsafe escape hatch
that discards bundle metadata, saved selections, and feature history while
skipping removal handlers; it warns because owned resources may remain behind.
After installation, `--bundle` may repeat the already recorded bundle set but
cannot add, omit, reorder, or replace it; use the lifecycle commands instead.

A portable bundle sets `"portable": true`. Its handlers, fact provider,
resources, and feature PATH entries must remain inside its package root. A
structured `facts` provider may report a host platform hierarchy and ephemeral
runtime environment facts as JSON; the core validates them without shell
evaluation. Explicit user environment overrides retain precedence.
`ENVY_NETWORK_PROXY` is applied only by core providers that fetch public
dependencies; explicit HTTP(S) proxy variables win, and bundle/internal
handlers do not inherit it automatically.

A bundle is a directory containing `envy.bundle.json`. Handlers use
structured `run`/`command` plus `args` fields and resolve relative to the owning
manifest; manifest strings are never evaluated as shell source.

Chezmoi sources are assembled in order into an owned working tree. Exact source
path collisions are rejected. Shared top-level shell profiles instead load
lexically ordered bundle fragments from `~/.config/envy/shell.d`. A bundle adds
tools to the managed toolchain by shipping a chezmoi-managed
`~/.config/mise/conf.d/NN-<bundle>.toml`. Machines with conf.d tools converge
through an unlocked `mise install` (core versions stay exact through the pins
in `config.toml`); machines without them keep the locked install.

Verification recomposes the configured chezmoi sources and compares the result
with the active composed tree, so edits inside core or bundle source trees
register as drift and converge on a plain `envy upgrade`.

## Features

| Feature | Preset | Purpose |
| --- | --- | --- |
| `smart-merge` | core | Initialize the JSON/text merge engine before managed-file convergence |
| `chezmoi` | core | Managed shell, tmux, Alacritty, Mise, and agent adapters |
| `mise` | core | Install the exact core tool set plus unlocked bundle conf.d layers |
| `path` | core | Generate the selected command environment |
| `terminal` | recommended | Ensure zsh/tmux through the native package manager and provide Alacritty on macOS |
| `agent-notifications` | recommended | Route Claude, Codex, Pi, and bundle-provided agent events through terminal BEL |
| `tmux-persistence` | recommended | Resurrect/Continuum layouts and agent-session metadata |
| `agent-assets` | recommended | Common QA/workflow assets plus manifest-selected bundle assets with ownership tracking |
| `adb` | optional | Select an existing Android SDK without downloading it |
| `secrets` | optional | Manage SOPS+age recovery, plaintext restoration, and identity transfer over SSH |
| `remote-development` | optional | Run a shared browser editor on a Linux/WSL host through OpenSSH |
| `remote-development-tmux` | optional | Add workspace-scoped persistent tmux terminals to the remote editor |

### Shell fragments

Envy preserves the host's `.bashrc`, `.zshrc`, and `.tmux.conf`, owning only a
marked include at the end of each. Chezmoi manages the included `bashrc`,
`zshrc`, and `tmux.conf` under `~/.config/envy`. Login shells defer the interactive
overlay until the end of the active Bash profile or Zsh `.zlogin`, so host login
settings finish before managed overrides. Noninteractive commands should use
`envy exec`; they do not initialize the interactive overlay.

Everything environment-specific loads from `~/.config/envy/shell.d`, which is
applied by Chezmoi like any other managed path:

- `*.pre.zsh` and `*.pre.bash` load before tool initialization, history, prompt,
  and aliases, but after host startup.
- `*.zsh` and `*.bash` load late, for aliases and helper functions.
- Other suffixes, such as `.sh`, are ignored by both loaders and can hold shared
  code that a Bash or Zsh fragment sources.

Machine-local additions belong in `~/.zshrc.local`, `~/.bashrc.local`, or
`~/.tmux.conf.local`, which load last and are never overwritten. Organization
configuration belongs in a bundle rather than in envy.
See [startup ownership and migration](docs/startup-integration.md).

### Tool provisioning

For noninteractive deployment, service setup, and commands launched through a
long-lived transport, use `envy exec -- COMMAND [ARG...]`. It loads the latest
generated `init-sh.env`, adds Envy's user-bin directory, and executes the command
with its original arguments, stdin, working directory, and exit status. It does
not install anything, take the lifecycle lock, load shell profiles or decrypted
secrets, or activate Mise shims. Use explicit pinned launchers or `mise exec`
when a tool needs version selection. Missing generated environment fails closed;
create it with the normal install/upgrade workflow first. Existing processes
keep their old environment until their normal setup/restart workflow is run.

Feature `env` entries support `PATH+` (append) and `PATH^` (prepend), each a
directory or an ordered array of directories. Use `PATH^` only when a feature
intentionally owns command selection ahead of inherited/system tools. Arrays
preserve their order; later features' prepend groups take precedence. Disabled
or unconverged features contribute neither. Portable bundles require both kinds
of absolute path to stay inside their package and name existing directories.
`envy exec` removes duplicate entries while preserving first occurrence.
Upgrade the Envy checkout before using a bundle that declares `PATH^`.

Chezmoi and Mise are used as found when they are already installed. When a tool
is missing, `pkg_ensure` resolves it in order: the exact pinned release recorded
in `dependencies.json`, then Homebrew on macOS, then any working copy already on
`PATH`. A pinned release is downloaded from upstream and installed into
`~/.local/bin` only when its SHA-256 digest matches the recorded value; an
unrecorded or mismatched digest fails closed rather than installing.

A tool found on `PATH` at some other version still converges — the pin is
reported as drift by `lib/dependencies.py` instead of blocking every feature
behind it. `envy` repins only binaries it installed itself, tracked by
`~/.local/state/envy/providers/<tool>.installed`, and `remove --purge`
refuses to delete an owned binary this host cannot reinstall.

Digests are recorded per platform from a network-capable host, and must be
refreshed whenever a pinned version changes:

```bash
python3 lib/provision.py record chezmoi
python3 lib/provision.py record mise
python3 lib/provision.py can-install chezmoi
```

### Remote development

Enable `remote-development` during `envy install --reconfigure` on a Linux or
WSL host, then connect from macOS, Linux, or WSL with the system OpenSSH client:

```bash
envy remote editor user@host /path/to/project
envy remote shell user@host --cwd /path/to/project
envy remote status user@host
envy remote doctor user@host
envy remote doctor user@host --verbose
```

`remote editor` prints a loopback URL, opens it in the default browser, and stays in
the foreground to own the SSH lease. Use `--no-browser` for PWA or manual
workflows and `--local-port PORT` when a stable local port is needed. No remote
TCP port is exposed: the pinned `code-server` process listens on a private Unix
socket and is reachable only through the SSH control connection.

`remote shell` keeps one Envy-owned connection in the foreground and provides a
private, connection-scoped callback to its originating machine. From that shell,
`envy remote editor --origin [PATH]` lazily starts the editor lease and browser
tunnel on the origin; `--via ROUTE` disambiguates multiple live origins. The
callback is a private Unix socket in each direction, never a reverse login or a
remote TCP listener, and all forwards and lazy leases are removed when the shell
ends normally. An abrupt connection loss can leave only an inactive socket
entry; the next shell preparation reaps owned entries after a conservative
five-minute age check. A shell records its transport for this return trip, but
persistent tmux
sessions deliberately ignore that inherited hint; use an explicit `--transport`
there when the configured default is not appropriate, for example
`envy remote editor --origin --transport ssh` (adding `--via ROUTE` when more
than one origin is active). The former
`envy remote open HOST [PATH]` spelling remains a compatibility alias but is
omitted from primary help.

SSH is the default transport. A trusted bundle may set
`settings.remote_development.preferred_transport` or users may pass
`--transport NAME`. External transports are accepted only through an exact,
executable, non-symlink adapter at
`$ENVY_BIN_DIR/nv-remote-transport-NAME`; Envy never discovers adapters on
`PATH`.

`remote doctor` is read-only. Its default output checks the local browser
opener and system OpenSSH client before running the remote checks. `--verbose`
also reports the selected local opener, SSH forwarding policy, and additional
remote engine and provisioning detail; it does not repair or reconfigure either
host. Envy explicitly disables agent and X11 forwarding for these processes
without changing SSH configuration. Before starting or restarting an editor,
Envy fully verifies its pinned version and provisioned tree. A failed check
does not stop an existing engine and directs the user to a focused upgrade.

One editor process is shared by all leases for the remote Unix user. The final
lease starts a 300-second shutdown grace period; a reconnect cancels it. Base
Envy uses Open VSX and installs no extensions. A trusted bundle can replace all
three registry endpoints and the grace period through
`settings.remote_development.extension_registry` and
`idle_grace_seconds` (0–3600). User editor data, interactively installed
extensions, and source trees survive both ordinary removal and purge. Envy's
provisioned Code OSS tree excludes the bundled Copilot Chat, GitHub,
GitHub Authentication, and Microsoft Authentication service integrations. It
also removes only the built-in browser entrypoints that the pinned artifact
advertises but does not ship, so those extensions use their included remote
Node entrypoints on the first connection. Extension discovery caches are
refreshed when the provisioned tree or installed extension inventory changes.

The browser client is the v1 adapter. Its session and engine boundary leaves
room for a future native client, but a VS Code-style native client will require
a compatible remote extension host and protocol negotiation rather than simply
reusing the browser engine. See [the design and security model](docs/remote-development.md).

Enable the separate `remote-development-tmux` feature for durable interactive
terminals. It depends on `tmux-persistence` and `remote-development`, adds an
`Envy Remote (tmux)` terminal profile, and uses a bounded workspace-derived
session name. Envy leaves existing tmux sessions running when the profile or
editor server is removed.

### Independent review records

The shared `review` skill provides an offline commit-bound controller for
explicitly requested independent review rounds. It records immutable input
digests, identity/evidence provenance, findings, and interrupted attempts.
Version 2 adds reviewer-led teams, derived coverage obligations, and separate
coordinator decisions while preserving existing v1 histories; a v2 ledger does
not accept a later v1 candidate. Version 3 explicitly adds
[same-session synthesis continuation](assets/agent-assets/skills/review/references/continuation.md)
for interrupted leads, retaining original attempts and unchanged researcher
records. It does not retroactively enable continuation of v1/v2 candidates or
authorize additional provider work. Native/manual
reviewers remain external adapters. The controller assumes no model pair,
provider launcher, or publication authority; overridable reviewer defaults belong
to the public skill, along with the baseline checklist and interactive versus
autonomous entry behavior. These are configurable workflow defaults, not
hardcoded schema constraints. Organization-specific availability/access bindings
and launch-evidence integration stay in private adapters behind generic extension
points. See the
[review bundle procedure](assets/agent-assets/skills/review/references/review-bundle.md),
[team protocol](assets/agent-assets/skills/review/references/team-review.md),
[checklist](assets/agent-assets/skills/review/references/checklist.md), and
[model-selection defaults](assets/agent-assets/skills/review/references/model-selection.md).

### Smart merge and managed files

The core `smart-merge` feature is initialized before Chezmoi and is an explicit
prerequisite for managed-file convergence. `bin/nv-smart-merge` handles identical
and one-sided changes, additive or three-way JSON, textual three-way merges,
and an optional external agent. Agent fallback is disabled by default. Enable
it explicitly with `--agent`, `ENVY_SMART_MERGE_AGENT`, or
`ENVY_SMART_MERGE_AGENT_COMMAND`.

`bin/nv-smart-merge-git` is the provider-neutral Git mergetool adapter. Install it
explicitly with `bin/nv-smart-merge-git-setup`; its agent policy also defaults to
`none`.

The Chezmoi conflict broker presents Enter-confirmed diff, overwrite, merge,
skip, and quit actions. Accepted local merges retain a managed base and hashes
under `~/.local/state/envy/chezmoi-merges` for later three-way updates.
`bin/nv-managed-json` exposes the additive JSON policy for application settings.

### Tmux and agent sessions

The persistence feature installs immutable Resurrect and Continuum revisions,
saves on detach/session-close/manual events, and restores when a new tmux server
starts. Selected Claude, Codex, and Pi adapters attach versioned session IDs,
working-directory hints, and transcript-path hints to panes.

Every save is a timestamped checkpoint; rapid manual saves stay distinct even
within the same second. The tmux action menu's `Session snapshots` entry (or
`nv-tmux-snapshot choose`) opens a paginated chooser that labels each
checkpoint with its agent count and restores the selected layout. Codex session
IDs are verified at save time against the primary non-subagent rollout file
held open by the running Codex process, correcting hook-reported IDs before
they are persisted; corrections are logged next to the snapshots.

Restoration invokes each agent's supported resume command. It does not preserve
process memory or copy transcript databases between hosts.

### Agent notifications

The notification feature uses terminal BEL as the transport across nested
shells, remote shells or SSH, and tmux. Claude and Codex receive additive
lifecycle hooks, and Pi uses the managed lifecycle extension. Bundles may add
adapter names and install integrations that invoke `nv-agent-notify` with the
matching name. The emitter writes directly to the originating tmux pane so
captured hook stdout does not swallow the alert. By default, it suppresses
alerts while that pane's tmux window has a focused client.

On macOS, Alacritty converts BEL into a visual flash and a deduplicated
Notification Center alert through `osascript`. macOS attributes these alerts to
Script Editor, which must be allowed under System Settings > Notifications.
Codex may also require one-time approval of the managed hooks through `/hooks`.
Terminal notifications require a live remote connection and attached tmux
client; use an out-of-band channel when disconnected delivery is required.

Adapters and focus behavior are manifest settings:

```json
{
  "settings": {
    "agent_notifications": {
      "adapters": ["claude", "codex", "pi"],
      "condition": "unfocused"
    }
  }
}
```

Adapter names use lowercase letters, digits, underscores, and hyphens.
`condition` accepts `unfocused` or `always`. Run
`nv-agent-notify --test` inside the target pane to test raw BEL delivery.

### Secrets

The disabled-by-default secrets feature restores a local plaintext runtime file
exclusively from SOPS documents encrypted to age recipients. Plaintext and
legacy string sources are rejected. Enable the feature before generating or
transferring its identity:

```sh
envy install --reconfigure
# Select secrets, then let the install converge its dependencies.
```

Feature installation applies the managed Mise configuration and installs the
locked `sops`, `age`, and `age-keygen` tools before running the secrets handler.
First convergence bootstraps the rest: a software age identity is generated at
the configured path when none exists, and when the plaintext target is present
but no encrypted source file exists yet, the target is encrypted to the
identity's recipient at the configured source path. An existing-but-invalid
source file is never overwritten. Only a machine with neither a plaintext
target nor a ciphertext source stays incomplete; convergence then fails with
guidance, and the transfer commands are available once the toolchain is
current.

Standalone installs default to `~/.secrets.sops`,
`~/.config/sops/age/keys.txt`, and a restored `~/.secrets`. A bundle or local
manifest may instead supply an explicit identity file and one or more typed
encrypted sources:

```json
{
  "settings": {
    "secrets": {
      "target": "~/.secrets",
      "age": {"identity_file": "~/.config/sops/age/keys.txt"},
      "sources": [{
        "type": "sops-age",
        "path": "~/persistent/secrets.sops.env",
        "input_type": "dotenv",
        "output_type": "dotenv"
      }]
    }
  }
}
```

The identity file contains one or more native age identities. Its configurable
path keeps private key material out of the manifest.

On the first machine, write the plaintext target (for example a shell fragment
of `export KEY=value` lines at `~/.secrets`), then let convergence generate the
identity and the encrypted source in one step:

```sh
envy upgrade --only secrets --force
envy doctor secrets --verbose
```

The equivalent manual `age-keygen`/`sops --encrypt` commands remain valid for
externally provisioned identities or hardware-backed setups.

To provision the same software identity on another trusted Unix host, enable
the secrets feature on the machine that will invoke the command, then use the
built-in SSH/SCP transfer instead of manually creating directories or fixing
permissions:

```sh
envy secrets push-key user@host
# Or, from a new machine:
envy secrets pull-key user@source-host
```

`push-key` and `pull-key` refuse to run unless the local envy installation
has the secrets feature enabled and its managed SOPS+age toolchain is current.
This check happens before any SSH connection; a missing local identity is valid
only for `pull-key`. Command help remains available before installation. If the
toolchain is incomplete, repair it with:

```sh
envy upgrade --only chezmoi,mise --force
```

Both transfer commands validate the software identity, inspect the relevant key
paths, display a private-key warning, ask once for confirmation, transfer
through `scp`, install atomically with mode `0600`, and verify the SHA-256 digest
over `ssh`. They are idempotent when the same identity is already present and
refuse a different destination identity unless `--force` is explicit. SSH
aliases and configuration are honored; `--port` and a home-relative
`--remote-path` cover simple exceptions. `--yes` is available for an
already-authorized non-interactive operation. On Unix, a private short-lived
OpenSSH control socket reuses the authenticated connection across inspection,
SCP, verification, and optional restore, avoiding repeated password or MFA
prompts.

The encrypted source remains transport-independent and is never copied by
either key-transfer command. Once it is available at the receiving end, add
`--restore` to run the remote upgrade after a push or the local upgrade after a
pull:

```sh
envy secrets push-key --restore user@host
envy secrets pull-key --restore user@source-host
```

This copies neither the plaintext target nor any other secrets. Use Git, a
private file-sync service, or another appropriate channel for the SOPS
ciphertext. After the identity and ciphertext are present, finish and verify the
local restore with:

```sh
envy upgrade --only secrets --force
envy doctor secrets --verbose
```

Use `binary` for an existing shell fragment because it round-trips `export`,
comments, and other shell syntax byte-for-byte. Use `dotenv` only for a strict
`KEY=value` document that SOPS may parse and normalize.

Identity files, encrypted sources, and the target must be regular files;
symlinks are refused. Identity permissions must exclude group and other access
on Unix. SOPS decrypts through a captured pipe, and installation is atomic with
mode `0600` on Unix. Windows targets inherit their directory ACL; envy does
not currently rewrite Windows ACLs. Contents and private identities are never
printed, backed up, or stored in envy state. Uninstall retains the user-owned
target, identity, and encrypted sources. The encrypted source is protected at
rest; the restored target is a plaintext runtime file protected by filesystem
permissions, not an in-memory-only secret agent.
`envy doctor secrets --verbose` performs a real decryption and comparison
check.

## State and ownership

| Path | Purpose |
| --- | --- |
| `~/.config/envy/state.json` | Schema-v3 selections, origins, bundle hashes, platform hierarchy, and results |
| `~/.config/envy/init-sh.env` | Generated environment sourced by managed shells |
| `~/.local/state/envy/` | Logs, backups, merge bases, agent metadata, and ownership ledgers |
| `~/.local/share/envy/chezmoi-source` | Composed, non-overlapping Chezmoi working tree |

Detached bundles retain their metadata, order, and feature state so reattaching
does not silently lose prior optional selections. An in-progress attach or
detach is also journaled in this file and is visible in `envy status`.

## Development

Bundles can opt into [interactive secrets sync](docs/secrets-sync.md) for
explicit, per-entry `envy secrets setup|merge|export` operations. The default
secrets mode remains recovery; interactive mode never unlocks during startup or
routine convergence.

### Adding A Feature

Add generic, portable features to `envy.json`; keep organization-, team-,
or machine-specific features in a bundle. Feature IDs are unique, lowercase
kebab-case names. Each definition requires a description and a
`core`, `recommended`, or `optional` tier, and may declare platform scope,
dependencies, environment values, and structured lifecycle handlers:

```json
{
  "example-tool": {
    "description": "Configure an existing example tool",
    "tier": "optional",
    "scope": {"darwin": true, "linux": true, "wsl": true},
    "depends_on": ["path"],
    "converge": {"run": "features/example-tool.py", "args": ["converge"]},
    "verify": {"run": "features/example-tool.py", "args": ["verify"]},
    "doctor": {"run": "features/example-tool.py", "args": ["doctor"]},
    "remove": {"run": "features/example-tool.py", "args": ["remove"]}
  }
}
```

Handlers run from their owning package root with `ENVY_FEATURE` and
`ENVY_FEATURE_ROOT` set. The CLI prepends `ENVY_BIN_DIR` (default
`~/.local/bin`) to `PATH`, including during a fresh install before the generated
environment exists. Convergence and non-purge removal must be idempotent
because interrupted bundle transactions may retry a handler. Verification must
be read-only, diagnosis should explain actionable drift, and removal must
delete only owned state while honoring `ENVY_DRY_RUN` and `ENVY_PURGE`.

Add non-core defaults to `recommended_features` when the recommended preset
should select them. Document the feature in the table above and add a focused
test.

For an installed feature that is being retired, retain a
[Deprecated definition](docs/feature-retirement/README.md). Compatible upgrades
clean only its owned integration, preserve user data and track verified retirement
without enabling or depending on a replacement. Bundle schema 2 explicitly
requires the `feature-retirement-v1` capability; older cores refuse it safely.

### Adding A Bundle

A bundle is a trusted directory rooted by `envy.bundle.json`. Version-1
bundles can contribute features, Chezmoi source trees, agent-asset manifests,
settings, environment facts, and non-reserved environment values:

```text
team-bundle/
|-- envy.bundle.json
|-- features/
|-- chezmoi/
`-- assets/
```

```json
{
  "version": 1,
  "id": "team-tools",
  "bundle_version": "1",
  "portable": true,
  "resources": {"chezmoi_sources": ["chezmoi"]},
  "features": {
    "team-tool": {
      "description": "Configure a team-provided tool",
      "tier": "optional",
      "scope": {"global": true},
      "converge": {"run": "features/team-tool.sh", "args": ["converge"]},
      "verify": {"run": "features/team-tool.sh", "args": ["verify"]}
    }
  }
}
```

Relative paths resolve from the bundle root. A portable bundle must keep its
handlers, fact provider, resources, and feature PATH entries inside that root.
Add `recommended_features` only for features the recommended preset should
select. An agent-asset manifest may declare exact legacy wrappers under
`launcher_predecessors`, using a lowercase `manager` and a `script` path
relative to that manifest. Envy adopts only a byte-for-byte matching generated
wrapper; every other pre-existing launcher remains a conflict. Validate
composition before lifecycle testing:

```bash
python3 lib/manifest.py compose \
  envy.json /path/to/team-bundle/envy.bundle.json >/dev/null
./bin/envy --bundle /path/to/team-bundle install \
  --preset recommended --dry-run
```

Use a temporary `HOME` and XDG state directories for full bundle tests. Bundle
paths and hashes become persistent installation state, so move or replace a
configured bundle deliberately.

The public agent-asset manifest uses version 2 and declares `common / pr-triage / 1`
for both Claude and Codex. Public-only fresh installation is supported. Migration
from a bundle's existing generic skill requires a compatible paired activation
release; see [the handoff contract](docs/agent-assets-handoff.md). Source publication
does not authorize managed activation or establish that an active harness reloaded.
The public `agent-assets` feature is Unix-scoped. Any v2 manifest promotes the
whole composed asset selection, including ordinary v1 bundle assets, to strict
recorded-link ownership. Ordinary nonpending convergence can recreate an absent,
still-selected ordinary link; changed entries and protected pairs require
reconciliation. See the handoff guide for inspection, cleanup and platform limits.
Ordinary v2 updates and removal checkpoint intent/progress before payload changes;
an interrupted operation resumes only its recorded action and exact selection.
Status, verify and doctor report a validated pending operation before resolving
current manifests or discovering sources. The launcher must be disjoint from
asset destinations and their required directories before any checkpoint or mutation.
All required checkpoint serialized-size capacity is admitted first; see the
handoff guide for disk-space and durability limits. Unknown staging and foreign
entries remain refusals, and completed ownership retains the existing v2 shape.
Even after removing all recorded payloads, v2 removal retains the ownership
ledger (including handoff provenance) and lock sidecar.
Protected source relocation is not automatic: moving an installer can also make
its old launcher unrecognizable. The guide distinguishes narrowly supported
feature-wide cleanup from restoring trusted sources at their canonical prefix.

### Optional nvm runtime

Enable `nvm` to use pinned upstream nvm and a pinned default Node in `~/.nvm`
(`ENVY_NVM_DIR` can select a dedicated alternative). Versions and source checksums
live in `dependencies.json`. Envy owns the nvm scripts/default alias; nvm owns
Node installations. Mise continues managing other tools and omits its global
Node entry when this feature is enabled. Existing Node installations and global
packages are retained, and adopted scripts/default aliases are backed up.

Managed Bash/Zsh selects the nearest `.nvmrc`, otherwise the default. Missing
project versions require an explicit `nvm install`; startup never downloads.
Interactive shells load nvm only when needed: the generated default already leads
`PATH`, so nvm is sourced on the first `nvm` command or when the applicable
`.nvmrc` or its contents change. Leaving a project restores the default; an
explicit `nvm use` persists until then.
The generated environment prefixes the configured default's native bin directory
while `nvm` is enabled and current. Ordinary `npm` resolves to that native
executable in `envy exec` and inherited processes; no npm wrapper is installed.
For noninteractive use, `nv-node node ...` and `nv-node npm ...` perform the same
selection without relying on shell startup. Controlled launchers can use
`nv-node --env-json [--default] [--system-bin DIR]` to prepare a runtime and
receive one JSON record. Version 1 contains `version`, `backend`, absolute
`node`/`npm` executable paths, `node_version`, `npm_version`, and `env`. Only
`PATH` and applicable `NVM_DIR`/`NVM_BIN` are exported; unrelated consumer
environment is preserved by applying that map. `--default` ignores project
requirements. An explicit system bin must contain matching native Node/npm;
without `--default`, a project `.nvmrc` is refused. Export never downloads, and
failure emits no success record. `envy doctor nvm` verifies the pin.

An enabled, current feature may record verified selection in
`data.node_runtime` with exactly `backend` (`nvm` or `system`) and `bin` (an
absolute runtime directory without traversal, PATH separators, or control
characters). The environment renderer prefixes that directory and exports
`ENVY_NODE_BACKEND`/`ENVY_NODE_BIN`. Feature records follow manifest order after
the core default, so a bundle's explicit selection takes precedence. Managed
nvm shell hooks honor a selected system backend.
Features may also record `data.environment_defaults`, a map of nonsecret
variable names to scalar strings. Defaults apply only while the feature is
enabled and current, and only when the caller's value is empty or unset. PATH,
home/workspace variables, nvm selection, and `ENVY_`/`XDG_` identity variables
cannot be supplied through this map. Values are quoted as data; credentials
must never be recorded here.
Network trust and private registries belong in environment bundles, not core.

### Developer Workflow Skills

See [the workflow guide](docs/developer-workflow.md) for intent routing,
proportionate execution, native procedures, and paired bundle migration.

### Testing

```bash
tests/integration.sh
tests/smart-merge.sh
tests/chezmoi-conflicts.sh
tests/agent-notifications.sh
tests/tmux-persistence.sh
tests/agent-assets.sh
tests/shell-smoke.sh
tests/agent-guidance.sh
tests/bundle-lifecycle.sh
python3 -m unittest discover -s tests -p 'test_*.py'
```

See `dependencies.json` for exact external revisions and licenses.
