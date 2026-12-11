# toolfetch

Browse and download tools from [jackspepper/tools](https://github.com/jackspepper/tools) without cloning the whole repo. Folders that are R packages (i.e. contain a top-level `DESCRIPTION` file) can be installed automatically via `pak`. Fetches from any branch (defaulting to `main`) or any tagged release of a tool, and skips the download when you already have the current version. Fully scriptable — pass `folder` directly to skip all prompts.

## Install

```r
install.packages("pak")
pak::pkg_install("jackspepper/tools/toolfetch")
```

(`devtools::install_github("jackspepper/tools", subdir = "toolfetch")` also works if you'd rather not add `pak`. Note `pak` caches repo metadata, so if you've just pushed changes and a reinstall isn't picking them up, that's the likely cause — try again after a few minutes or use `devtools` for an immediate pull.)

`pak` is only required if you want automatic package installation (`install = "auto"`); it's listed under `Suggests`, not a hard dependency.

## Usage

```r
library(toolfetch)

# Interactive numbered menu, downloads into ./<tool_name>/
tools_fetch()

# Skip the menu, grab a specific folder
tools_fetch("incucyte_parse_confluency")

# Place files directly in the cwd instead of a subfolder
tools_fetch("96_well_plate_editor", subfolder = FALSE)

# List folders without downloading
tools_list()

# List folders on a different branch
tools_list(branch = "dev")

# List available branches
tools_branches()

# Force a recheck of the repo (cache normally refreshes weekly)
tools_refresh()
tools_fetch(refresh = TRUE)

# List a tool's released versions, then fetch one
tools_versions("toolfetch")
tools_fetch("toolfetch", version = "0.4.0")

# Prefer download-directory.github.io in the browser instead
tools_fetch("96_well_plate_editor", browse = TRUE)
```

### Fetching from a branch

By default, everything fetches from `main`. Pass `branch` to work against
tools that are still in development on another branch:

```r
# Scripted: fetch a specific folder from a specific branch
tools_fetch("toolfetch", branch = "dev")

# List folders on that branch first
tools_list(branch = "dev")

# See what branches exist
tools_branches()
#>  1. dev
#>  2. main  (default)
#>  3. someone/feature-x
```

Calling `tools_fetch()` interactively with no arguments now shows a branch
menu first, before the folder menu:

```r
tools_fetch()
#> Available branches in jackspepper/tools:
#>
#>  1. dev
#>  2. main  (default)
#>
#> Enter a number to select a branch (or Enter for 'main', 0 to cancel):
```

Press Enter to accept the default (`main`) and go straight to the usual
folder menu, or pick a number to browse that branch's folders instead.

Passing `folder` directly (the scripted path) skips the branch prompt
entirely and uses `main` unless `branch` is also given — so existing
scripted calls like `tools_fetch("toolfetch", force = TRUE)` are
unaffected by this change.

The folder listing is cached separately per branch, so checking `dev`
doesn't invalidate or overwrite the cached listing for `main`, and each
refreshes independently on its own weekly schedule (or via `refresh =
TRUE`).

### Overwriting an existing download

By default, `tools_fetch()` refuses to write into a destination folder that
already exists and has files in it:

```r
tools_fetch("toolfetch")
#> Error: Destination '.../toolfetch' already exists and is not empty.
#> Use force = TRUE to overwrite.

# Wipe the existing folder and redownload fresh
tools_fetch("toolfetch", force = TRUE)
```

### Skipping unchanged tools

Before downloading, `tools_fetch()` checks whether you already have the
current version and skips the download if so:

| Folder contains | Compared against |
|---|---|
| `DESCRIPTION` (R package) | the installed version of the package |
| `VERSION` (plain tool) | the `VERSION` file in your existing download |
| neither | always downloaded |

```r
tools_fetch("toolfetch", install = "auto")
#> 'toolfetch' is already up to date. Skipping download.

# Bypass the check and redownload regardless
tools_fetch("toolfetch", install = "auto", force = TRUE)
```

Only the version number is compared, so if you push changes without bumping
`Version` / `VERSION`, use `force = TRUE`. The package check is not applied
when `install = "never"`.

Two limitations to be aware of:

- An installed package doesn't record which branch it came from, so fetching
  `dev` after `main` at the same version is skipped. Use `force = TRUE`, or
  bump the version on `dev`.
- If GitHub can't be reached, the check is abandoned and the normal download
  is attempted (which reports its own error if the network is down).

### Fetching a specific version

Pass `version` to fetch a released version of a tool instead of the head of a
branch:

```r
# What's been released?
tools_versions("toolfetch")
#>  1. 0.5.0  (tag: toolfetch-v0.5.0)
#>  2. 0.4.1  (tag: toolfetch-v0.4.1)
#>  3. 0.4.0  (tag: toolfetch-v0.4.0)

# Fetch (and install) one of them
tools_fetch("toolfetch", version = "0.4.0", install = "auto")
```

Versions are resolved against the repo's git tags. Because `jackspepper/tools`
holds many tools, a tool's releases are tagged with its name as a prefix. For
plain tools that's the folder name; for R packages it's the **package name**
(the `Package` field in the folder's `DESCRIPTION`), which can differ from the
folder name, so you don't need to know it:

| Folder | Tag | Fetch with |
|---|---|---|
| `toolfetch` | `toolfetch-v0.4.0` | `version = "0.4.0"` |
| `qPCR_pipeline` | `qpcrpipeline-v0.3.2` | `tools_fetch("qPCR_pipeline", version = "0.3.2")` |
| `protocol3_parse_reports` | `protocol3Parser-v0.1.2` | `tools_fetch("protocol3_parse_reports", version = "v0.1.2")` |

The following are also accepted: `v` is optional, `-`, `/` or `_` can separate
prefix and version (`toolfetch/v0.4.0`), the prefix is matched case-insensitively,
the full tag name can be given as `version`, and a repo-wide tag such as `v2.0`
is used if no tool-specific tag matches.

If nothing matches and the value looks like a commit SHA (7-40 hex characters),
it is fetched as that commit. An unknown version errors and lists the versions
that exist for the tool.

`folder` is required with `version`, and `version` can't be combined with
`branch`. The up-to-date check compares against the requested release, so
asking for an older version than the one installed goes ahead and downloads it.

To create a release, tag the commit, e.g.
`git tag toolfetch-v0.5.0 && git push origin toolfetch-v0.5.0`.

### GitHub rate limits

Unauthenticated GitHub API calls are limited to 60 per hour. If the
environment variable `GITHUB_PAT` (or `GITHUB_TOKEN`) is set, toolfetch sends
it with its requests, which raises that limit. A rate-limit failure
(HTTP 403/429) says so in its error message.

### Installing packages found in the repo

If the chosen folder contains a top-level `DESCRIPTION` file, it's treated as
an R package. What happens next is controlled by `install`:

| `install =` | Behaviour |
|---|---|
| `"ask"` (default) | Prompts interactively if a package is detected and the session is interactive. In non-interactive sessions, behaves like `"never"`. |
| `"auto"` / `TRUE` | Installs via `pak::pkg_install()` immediately, no prompt. |
| `"never"` / `FALSE` | Never installs, even if a package is detected. |

```r
# Interactive: will ask "Install 'mypkg' now with pak? [y/N]"
tools_fetch("mypkg")

# Scripted: install with no prompts
tools_fetch("mypkg", install = "auto")

# Just grab the files, never install
tools_fetch("mypkg", install = "never")
```

### Cleaning up after package install

If you only wanted the package installed (not the downloaded source kept
around), pass `cleanup = TRUE` (default behaviour). This deletes `dest_dir` after a successful
`pak` install — the package remains installed in your R library, but the
downloaded folder is removed:

```r
tools_fetch("mypkg", install = "auto", cleanup = TRUE)
```

`cleanup` only has an effect if the folder is a package *and* an install
actually ran (i.e. it's ignored for plain tool folders, and ignored if
`install = "never"` or an `"ask"` prompt was declined).

### Fully scripted / automated use

For use in scripts, CI, or scheduled jobs, combine `folder`, `force`, and
`install` to run with zero prompts:

```r
tools_fetch(
  "toolfetch",
  force   = TRUE,   # overwrite any existing download
  install = "auto", # install via pak if it's a package, no prompt
  cleanup = TRUE,   # remove the downloaded source once installed
  quiet   = TRUE    # suppress status messages
)

# Same, but pinned to a specific branch instead of main
tools_fetch(
  "toolfetch",
  branch  = "dev",
  force   = TRUE,
  install = "auto",
  cleanup = TRUE,
  quiet   = TRUE
)
```

Note: `tools_fetch()` errors immediately if `folder = NULL` and the session
is non-interactive (e.g. run via `Rscript`), rather than hanging on a menu
prompt — always pass `folder` explicitly for scripted use.

### Return value

`tools_fetch()` returns (invisibly) a list:

```r
list(
  dest_dir   = "...",   # path the files were written to (may no longer
                         # exist on disk if cleaned_up is TRUE)
  branch     = "main",  # branch fetched from (NA when `version` was used)
  ref        = "main",  # branch, tag or commit actually fetched
  version    = NA,      # requested version (NA when fetching a branch)
  is_package = TRUE,    # whether a top-level DESCRIPTION was found
  installed  = TRUE,    # whether pak install actually ran
  cleaned_up = TRUE,    # whether dest_dir was deleted post-install
  skipped    = FALSE    # TRUE if the version check found nothing to download
)
```

If the version check found nothing to do, `skipped` is `TRUE`, `is_package` is
`NA`, and nothing was downloaded or installed.

## How it works

- `tools_list()` / `tools_fetch()` check a local cache (`tools::R_user_dir("toolfetch", "cache")`)
  of the repo's top-level folder names, refreshed automatically once a week. The cache is
  keyed per branch, so `main` and `dev` (for example) are tracked independently.
- `tools_branches()` similarly caches the repo's branch list, refreshed weekly.
- `refresh = TRUE` (or `tools_refresh()`) forces an immediate recheck via the GitHub contents API,
  for whichever branch was requested (default `main`).
- `tools_fetch()` downloads the chosen folder's files directly (recursively) via the GitHub
  contents API — no token needed for this public repo, no browser required.
- Package detection (top-level `DESCRIPTION` file) is determined from the same file listing
  used for download, so it costs no extra API calls.
- A version check (remote `DESCRIPTION`/`VERSION` via `raw.githubusercontent.com`) runs before any
  download and skips it when you're already up to date.
- `version` is resolved against the repo's git tags (`tools_versions()` lists them) and the folder
  is then downloaded at that tag instead of a branch head. For packages the tag prefix comes from
  the `Package` field of the folder's `DESCRIPTION` (read from `raw.githubusercontent.com`).
- `force = TRUE` bypasses that check and deletes the destination directory's existing contents before writing.
- `browse = TRUE` instead opens `download-directory.github.io` for a manual zip download.
