git-open
========

git open [~/path/to/repo]

Usage
-----

```
git-open [~/path/to/repo]
git open [~/path/to/repo]

# open the current branch's page instead of the repo root
git-open -b [~/path/to/repo]
git open -b [~/path/to/repo]
```

Requirements
------------

- git command (in PATH)
- [fennel](https://fennel-lang.org/) (e.g. `brew install fennel`)

Install
-------

Put `git-open` and `remote.fnl` in the same directory somewhere in your PATH
(`git-open` resolves `remote.fnl` relative to its own location).

Or build a self-contained executable (runs on plain `lua`):

```
echo '#!/usr/bin/env lua' > git-open.lua
fennel --compile --require-as-include --skip-include fennel git-open >> git-open.lua
chmod +x git-open.lua
```

Test
----

```
fennel remote_test.fnl
```

Author
------

Daisuke Murase (typester)

License
-------

MIT
