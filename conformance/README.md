# Conformance

`run.sh` runs snip on published cases and fails if one gives another result, then times it on 37 kinds of texts that make work grow. It needs an installed Rattle toolchain 0.27.376.

| Folder | From | Licence |
|---|---|---|
| `css-parsing-tests/` | https://github.com/SimonSapin/css-parsing-tests at `203ce36bffd617db7f118c551e32794561fb273d`, without its files for colors | CC0, in `LICENSE` |
| `wpt/` | https://github.com/web-platform-tests/wpt at `6b199f22bf686136202e5c769181b37d5eff4fea`, three pages of `css/css-syntax`. The program reads the calls of their test functions | 3-Clause BSD, in `LICENSE.md` |

`SHA256SUMS` pins each file. `MOVED` in `src/main.rt` has the cases for which the standard has changed since they were written, each with its reason. None of this folder is part of the can.

The program does more when it is run by hand: `results FILE` writes what snip makes of each `[kind, text]` in a list in JSON, to compare it with another reader, `written FILE` writes the tokens of each text and reads them again, and
`file FILE` tells the time and memory for one sheet.
