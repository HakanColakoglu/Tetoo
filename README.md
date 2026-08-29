# tetoo

A registry for your terminal commands.

Shell helpers grow into hundreds of lines of `.zshrc` you can't list, search,
or document. tetoo moves them into a directory it owns, gives every command a
description, and puts a real CLI in front of the whole thing. Your `.zshrc`
keeps one line.

```
source ~/.tetoo/init.zsh
```

## Model

Two levels: **tools** and **subcommands**. A tool becomes a real shell function,
so it's called the way you'd call anything else:

```
cg find tournament          # tool = cg, subcommand = find
```

Each subcommand is one file. Registry, on disk:

```
tools/
  cg/
    _tool.meta        description + usage for the tool itself
    _lib.zsh          shared helpers, sourced before every subcommand
    find.zsh          one file per subcommand
    find.meta         desc / usage / tags / created / updated
    remove.zsh
    rm.zsh -> remove.zsh    a symlink is an alias
    _main.zsh         optional: runs when no subcommand matches
```

Plain text throughout — greppable, diffable, reviewable in a pull request.

## Usage

**Registering**

```
tetoo add cg find                    register (writes a stub)
tetoo edit cg find                   open it in $EDITOR
tetoo remove cg find                 unregister
tetoo rename cg find search          rename a subcommand
tetoo rename cg gitx                 rename a tool
tetoo alias cg remove rm             a second name for a subcommand
```

`rename` takes two words for a tool and three for a subcommand, so
`tetoo rename cg gitx` renames the tool and `tetoo rename cg find search`
renames the subcommand. It moves the `.zsh` and `.meta` together, repoints any
aliases that pointed at the old name, and fixes their descriptions. What it
cannot fix is the code itself — help text, comments and helper names still say
the old name — so it lists the files that still mention it and leaves the
judgement to you.

There is no way to move a subcommand to a *different* tool. Subcommands depend
on their tool's `_lib.zsh`, so the move would leave code that no longer
resolves. Copy it across by hand and take the helpers it needs with it.

`add` only registers; `edit` is a separate step. Nothing opens an editor
behind your back, and adding is scriptable.

**Finding out what you have**

```
tetoo list                           every tool, with descriptions
tetoo list cg                        one tool's subcommands
tetoo search branch                  names, descriptions and code
tetoo explain 'cg find'              what it does, plus metadata
tetoo show 'cg find'                 the implementation
tetoo path 'cg find'                 its file path
```

**Documenting**

```
tetoo describe -k 'cg find' -v 'Find branches matching keywords'
tetoo describe -k 'cg find' -u 'cg find <keyword(s)>' -t 'git, branch'
```

Descriptions aren't just for `tetoo explain` — they *are* each tool's `--help`.
Running `cg` with no arguments prints a usage page generated from the registry,
so documenting a command and giving it help are the same act.

**Housekeeping**

```
tetoo run cg find x                  run without shell integration (subshell)
tetoo reload                         reload tools into the current shell
tetoo doctor                         check the installation
```

`add`, `remove`, `rename` and `alias` reload automatically, so a new or renamed
tool works immediately without starting a new shell. One exception: zsh runs
each side of a pipeline in a subshell, so `tetoo add foo | tee log` cannot
change the shell you typed it in. Run `tetoo reload` afterwards.


Keys can be quoted or split: `tetoo explain 'cg find'` and
`tetoo explain cg find` are the same.

## Implementations are sourced, not executed

When you run `cg find`, tetoo **sources** `tools/cg/find.zsh` into your current
shell. That's deliberate — it's what a hand-written `.zshrc` function could do,
and several things depend on it:

- session state survives between calls (`cg find` caches its matches so
  `cg checkout -e 2` can refer to them by number)
- a command can `cd`, set variables, or change shell options
- `return` works; **never use `exit`** — it would kill the shell

`tools/<tool>/_lib.zsh` is sourced first when present, so subcommands of one
tool can share helpers.

`tetoo run` executes in a subshell instead. Convenient for scripts, but session
state won't survive.

## Install

```
git clone <repo> tetoo && cd tetoo
./install.zsh --zshrc
exec zsh
tetoo list
```

The installer **copies** tetoo out of the checkout, so the clone is disposable
afterwards — delete it, move it, or check out a different branch, and your
installed tetoo is unaffected.

Code and registry live in separate places on purpose:

```
~/.local/share/tetoo/     code — replaced wholesale on every upgrade
  bin/ lib/ share/        the program
  bundled/                pristine copy of the tools this version shipped
  VERSION
~/.tetoo/
  init.zsh                → the prefix; the stable path .zshrc points at
  tools/                  your registry — never overwritten
~/.local/bin/tetoo        → the prefix
```

`.zshrc` points at `~/.tetoo/init.zsh` rather than at the prefix, so the code
can move without touching your dotfiles.

| Flag | |
|---|---|
| `--zshrc` | add (or on uninstall, remove) the `source` line in `~/.zshrc`, backing it up first |
| `--prefix <path>` | where the code goes (default `$XDG_DATA_HOME/tetoo`) |
| `--home <path>` | where the registry goes (default `~/.tetoo`) |
| `--bindir <path>` | where the `tetoo` symlink goes (default `~/.local/bin`) |
| `--uninstall` | remove the code, **keep** the registry |
| `--uninstall --purge` | remove the registry too (requires typing `purge`) |

### Upgrading

Re-run `./install.zsh` from a newer checkout. The code is replaced wholesale, so
a deleted file never lingers. Your registry is a different matter, and the
bundled tools get three-way treatment:

- a file you never touched → updated silently
- a file you edited → **kept**, with the new version parked beside it as
  `<name>.zsh.tetoo-new` (that suffix isn't `*.zsh`, so it is not registered as
  a subcommand). `tetoo doctor` lists what is waiting.
- a tool you wrote → never touched at all

This works because the prefix keeps `bundled/`, a pristine copy of what the last
install shipped. Comparing your file against *that* is what distinguishes "never
edited" from "edited to look different".

### Running from a checkout

`bin/tetoo` and `share/init.zsh` resolve their own location, so a clone works
without installing anything — handy for development. `tetoo doctor` says
`mode: running from a checkout` so you can tell the two apart.

## Layout

```
bin/tetoo             the CLI
lib/core.zsh          paths, validation, metadata I/O
lib/registry.zsh      the management commands
lib/runtime.zsh       dispatch + tool functions (loaded into your shell)
share/init.zsh        the one line .zshrc sources
share/completion.zsh  zsh completion for tetoo and every registered tool
tools/                the registry
tests/run.zsh         test suite (sandboxed; touches nothing real)
tests/install.zsh     install/upgrade/uninstall lifecycle, in a fake HOME
tests/on-pty.py       runs a command with stdout on a real pty
```

Pure zsh, no dependencies. `bat` is used for `tetoo show` if you have it.

## Bundled tool: cg

Git branch helper, for repos with long ticket-prefixed branch names.

```
cg find <keywords>            branches containing every keyword (local + origin)
cg findout <keywords>         same, but check out when exactly one matches
cg set <branch> <alias>       save a short alias
cg set -e <n> <alias>         save an alias for result #n of the last find
cg checkout <alias>           check out a saved alias
cg checkout -e <n>            check out result #n of the last find
cg checkout -                 previous branch
cg list                       saved aliases
cg remove <alias>             delete one (also: cg rm, cg unset)
```

Aliases live in `~/.cg_aliases` (override with `CG_ALIAS_FILE`). Note they are
global, not per-repository — the same alias name can't mean different branches
in different projects.

## Tests

```
./tests/run.zsh
```

Runs the CLI suite and then the install suite. The CLI tests use a sandbox
`TETOO_HOME` with a throwaway git repo; the install tests run with `HOME`
pointed at a sandbox, so the paths `install.zsh` derives from it land there too.
Neither touches `~/.tetoo`, `~/.zshrc`, `~/.local`, or `~/.cg_aliases`.

Part of the suite runs through `tests/on-pty.py`, which puts stdout on a real
pty. Capturing output makes `[[ -t 1 ]]` false and silently skips every
terminal-only branch — colour setup among them — so a crash that only happens
in a real terminal is otherwise invisible to the tests.
