# toolfetch 0.5.1

## Bug fixes

* `version` and `tools_versions()` now find tags for R packages whose package
  name differs from their folder name. Packages are tagged with the package
  name (e.g. `qpcrpipeline-v0.3.2`, `protocol3Parser-v0.1.2`), not the folder
  name (`qPCR_pipeline`, `protocol3_parse_reports`). For a package folder, the
  package name is read from the `Package` field of its `DESCRIPTION` on the
  default branch and used as a tag prefix alongside the folder name. If that
  file can't be fetched, only the folder name is tried; an exact tag name can
  always be passed as `version`.
* Tag prefix matching now ignores case, so a tag like `protocol3Parser-v0.1.2`
  is found regardless of how the name is capitalised in `DESCRIPTION` or the
  folder. The real tag name is still what gets fetched.

# toolfetch 0.5.0

## New features

* **Install or fetch a specific released version of a tool.**
  `tools_fetch()` gains a `version` argument, resolved against the repo's git
  tags. Tools are expected to be tagged with the folder name as a prefix
  (`toolfetch-v0.4.0`; `toolfetch-0.4.0`, `toolfetch/v0.4.0` and
  `toolfetch_v0.4.0` also work).
  * `version = "0.4.0"` and `"v0.4.0"` are equivalent; an exact tag name is
    accepted as-is, and a commit SHA (7-40 hex characters) is used directly
    when no tag matches.
  * `folder` is required with `version`, and it can't be combined with
    `branch`.
  * An unknown version errors with the versions that do exist for that tool.
  * The up-to-date check compares against the requested release, so asking
    for an older version than the one installed proceeds with the download.
  * `browse = TRUE` opens the folder at the pinned tag.
* New `tools_versions(folder)` lists a tool's released versions (newest
  first) and the tag each maps to. With no `folder` it returns every tag in
  the repo.
* `tools_fetch()`'s return list gains `ref` (the branch, tag or commit
  actually fetched) and `version` (the requested version, or `NA`). `branch`
  is `NA` when `version` is used.
* GitHub requests send a token from `GITHUB_PAT` (or `GITHUB_TOKEN`) when one
  is set, raising the unauthenticated API rate limit of 60 requests/hour.
  Rate-limit failures (HTTP 403/429) now say so and suggest setting a token.

## Improvements

* The version check from 0.4.1 no longer aborts when GitHub can't be reached
  (offline, DNS or connection errors): it falls back to the normal download
  path, which then reports its own error if the network really is down.
* `tools_fetch()` always returns `skipped` (`FALSE` when a download happened),
  so the result list has the same shape on every path.
* Documented that the version check can't tell branches apart: an installed
  package doesn't record where it came from, so fetching a different branch
  at the same version is skipped (use `force = TRUE`).

## Bug fixes

* Folder names containing regular-expression characters (such as `.` or `+`)
  are now matched literally when computing relative file paths during
  download, instead of being interpreted as a regular expression.

## Internal

* Added a testthat suite covering version comparison, the up-to-date check,
  tag/version resolution, token handling, relative-path handling and the
  skip/force/pinned-version paths of `tools_fetch()`. `testthat (>= 3.2.0)`
  and `withr` are now in `Suggests`.
* Removed the build artefacts `Packaged:`, `Author:` and `Maintainer:` from
  `DESCRIPTION`; they are generated from `Authors@R`.

# toolfetch 0.4.1

## New features

* `tools_fetch()` now does a cheap version check before downloading and skips
  the download entirely when there's nothing to update:
  * **R packages** (folder has a `DESCRIPTION`): the remote `Version` is
    compared with the installed version of the package.
  * **Other tools** (folder has a `VERSION` file): the remote `VERSION` is
    compared with the `VERSION` file in the existing download at the
    destination.
  * Folders with neither file are always downloaded, as before.
  * `force = TRUE` bypasses the check. The package check is also skipped when
    `install = "never"`, since only the files matter then.
  * Versions are compared as version numbers when they parse (e.g. `1.2.0`),
    otherwise as exact strings.
  * Only the version number is compared, so changes pushed without a version
    bump are not detected (use `force = TRUE`).
* The check reads single files from `raw.githubusercontent.com`, which does
  not count against the GitHub API rate limit.
* When the download is skipped, `tools_fetch()` returns `skipped = TRUE` (and
  `is_package = NA`) in its result list.

# toolfetch 0.4.0

## New features

* All fetching/listing functions gain a `branch` argument, so tools can be
  browsed and fetched from any branch of `jackspepper/tools` — not just the
  default (`main`) — to test in-development work before it's merged.
  `branch = NULL` (the default everywhere) resolves to `main`.
  * `tools_list(branch = ...)`, `tools_refresh(branch = ...)`,
    `tools_fetch(branch = ...)` all accept it.
  * `tools_fetch()`'s interactive menu (when both `folder` and `branch` are
    left `NULL`) now shows a branch picker first, defaulting to `main` on
    Enter, before showing that branch's folder menu. Passing `folder`
    explicitly (scripted use) skips the branch prompt entirely and just
    uses `main` unless `branch` is also given.
  * The folder-listing cache is now kept per-branch, so switching branches
    doesn't invalidate or clobber the cache for other branches.
* New `tools_branches()` lists branches in `jackspepper/tools`, with the
  same caching/`refresh` behaviour as `tools_list()`. The default branch is
  marked in the printed output.
* `tools_fetch()`'s return list gains `branch` (character), the branch
  actually fetched from.

# toolfetch 0.3.0

## New features

* `tools_fetch()` gains a `cleanup` argument. If `TRUE`, the downloaded
  folder is deleted after a package install actually runs via `pak`,
  leaving only the installed package (no source folder left behind). Has no
  effect for non-package folders, or if `install` doesn't end up installing
  anything.
* `tools_fetch()`'s return list gains `cleaned_up` (logical), indicating
  whether `dest_dir` was removed.

# toolfetch 0.2.0

## New features

* `tools_fetch()` gains a `force` argument. By default, fetching into a
  destination that already exists and contains files now errors instead of
  silently merging/overwriting; pass `force = TRUE` to delete the existing
  contents and redownload fresh.
* `tools_fetch()` gains an `install` argument (`"ask"` / `"auto"` / `"never"`,
  also accepts `TRUE`/`FALSE`) controlling whether folders detected as R
  packages (top-level `DESCRIPTION` file) are installed via `pak`. `"auto"`
  installs with no prompt, suitable for scripts and CI.
* `tools_fetch()` can now be fully automated: passing `folder` together with
  `force` and/or `install` runs with zero interactive prompts. Calling it
  with `folder = NULL` in a non-interactive session (e.g. `Rscript`) now
  errors immediately with a clear message instead of hanging on `readline()`.
* `tools_fetch()` now returns (invisibly) a list — `dest_dir`, `is_package`,
  `installed` — instead of just the destination path, so scripts can branch
  on the outcome.

## Notes

* `pak` moved from an implicit runtime dependency to `Suggests`; it's only
  needed when `install` triggers an actual package installation.
* Package detection reuses the file listing already fetched for download, so
  it adds no extra GitHub API calls.

# toolfetch 0.1.0

* Initial release: `tools_list()`, `tools_fetch()`, `tools_refresh()`.
