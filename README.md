# tree-sitter-cssex

A Tree-sitter grammar for [CSSEx](https://github.com/mnussbaumer/cssex), with
an Emacs major mode tested on **Emacs 30.2**.

Repository: [cocktail-ware/tree-siter-cssex](https://github.com/cocktail-ware/tree-siter-cssex).
The repository URL uses `tree-siter` (one `t`); the grammar and package keep the
standard `tree-sitter-cssex` name.

## Install in Emacs 30.2

No MELPA registration is required. Evaluate this once:

```elisp
(require 'package-vc)
(package-vc-install
 '(cssex-ts-mode
   :url "https://github.com/cocktail-ware/tree-siter-cssex"
   :branch "main"
   :lisp-dir "emacs"))
```

This is a one-time installation command; do not run it unconditionally at every
startup. The installed package registers `.cssex` files through its autoloads.
With normal Emacs package initialization enabled, opening a `.cssex` file then:

1. Activates `cssex-ts-mode`.
2. Offers to download and compile the CSSEx grammar if it is missing.
3. Enables CSSEx highlighting, indentation, Imenu, and defun navigation.

The grammar is built by Emacs's `treesit-install-language-grammar`, directly from
the generated C sources included here. Users need an Emacs built with Tree-sitter
support, Git, and a working C compiler/linker on `exec-path`. They do **not** need
Node.js, npm, or the Tree-sitter CLI. Compilation prerequisites apply on Windows
as well as Linux and macOS.

If installation is declined or fails, CSS editing remains available. The mode
asks at most once per Emacs session. The setting is
`cssex-ts-mode-grammar-install-policy`; the manual command remains
`cssex-ts-mode-install-grammar`. The old setting name is an obsolete alias.
To retry, run
`M-x cssex-ts-mode-install-grammar`, then `M-x cssex-ts-mode`.

To disable automatic prompting:

```elisp
(setq cssex-ts-mode-grammar-install-policy nil)
```

### Indentation

TAB reindents the current line rather than inserting another tab. Indentation
uses spaces and defaults to `css-indent-offset` (normally four spaces) when the
mode is loaded. Override it with:

```elisp
(setq cssex-ts-mode-indent-offset 4)
```

Embedded Elixir regions keep their existing indentation.

### Update an existing installation

Run `M-x package-vc-upgrade RET cssex-ts-mode RET` to update the mode, then
`M-x cssex-ts-mode-install-grammar` to rebuild the grammar. Restart Emacs afterward
to load the new grammar library and mode together. Updating the Lisp package
alone does not rebuild an already installed grammar.

### Use a local checkout

Replace `/absolute/path/to/tree-sitter-cssex` with this checkout's location:

```elisp
(add-to-list 'load-path "/absolute/path/to/tree-sitter-cssex/emacs")
(require 'cssex-ts-mode)
(setq cssex-ts-mode-grammar-source
      '(cssex "/absolute/path/to/tree-sitter-cssex" nil "src"))
```

Now open a `.cssex` file and accept the grammar installation prompt. Emacs builds
from the local checkout. Use `nil` for the revision in local source recipes so
Emacs does not try to check out a branch in your working directory.

### Install just the grammar

For other Emacs modes or a manual setup:

```elisp
(add-to-list 'treesit-language-source-alist
             '(cssex "https://github.com/cocktail-ware/tree-siter-cssex" "main" "src"))
```

Then run `M-x treesit-install-language-grammar RET cssex RET`. Installing a grammar
alone does not install an editing mode. An existing user recipe in
`treesit-language-source-alist` takes precedence over this mode's default recipe.

### MELPA

MELPA is an optional distribution channel for `cssex-ts-mode`, independent of the
grammar download. `packaging/melpa-recipe` contains a proposed recipe. It can be submitted to MELPA for review. Acceptance
is not automatic. Even with MELPA, users install the mode once before it can
recognize `.cssex` files and offer the grammar download.

## Supported syntax

- CSS selectors, declarations, values, comments, and at-rules from the vendored CSS grammar.
- Nested selectors, including leading and trailing `&`, and trailing combinators
  such as `&.corner-big > { ... }`.
- `$!`, `$?`, `$()`, `$*!`, `$*?`, and `$*()` variable declarations.
- `<$name$>` interpolation and `$::name` / `@::name` references.
- `@!`, `@?`, and `@()` Elixir assigns.
- `@include`, `@expandable`, and `@apply` with `!` / `?` expansion modes.
- `@fn` declarations and `@fn::` calls, including CSS context arguments and
  standalone calls with or without a trailing semicolon.
- EEx expressions and template blocks, and nested media query conjunctions.

This parser builds syntax trees; it does not evaluate CSSEx or enforce its
variable scoping, function arities, or selector semantics.

### Embedded Elixir

Assign values, function bodies, and EEx template bodies are opaque named nodes.
The scanner follows CSSEx's delimiter rules: assigns end at semicolon + newline;
functions end at `end;` + newline; EEx tracks template tags. Both `end;` and
`do %>` require a word boundary, so identifier suffixes such as `legend;` and
`undo %>` stay inside their code regions. EOF is also accepted
after the declaration/function terminator for editing convenience. CSSEx's
upstream parser does not interpret Elixir string syntax when finding these
terminators, and this grammar follows that behavior.

There is no detailed Elixir highlighting, validation, or automatic reindentation
inside these regions yet. Existing indentation is preserved. In particular,
this mode does not require the Elixir Tree-sitter grammar. Function context
arguments are parsed permissively because CSSEx accepts arbitrary source there.
As with the upstream CSS grammar, support for newer CSS syntax may need extending.

## Development and verification

Developers need Node.js, Tree-sitter CLI **0.24.7**, a C compiler, and Emacs 30.2
with Tree-sitter support:

```sh
npm install
make generate
make check
```

Commit the generated `src/parser.c`, `src/grammar.json`, `src/node-types.json`, and
`src/tree_sitter/` headers. The parser targets **ABI 14**, compatible with Emacs
30.2 and older Tree-sitter runtimes that support that ABI.

`make check` byte-compiles the Emacs mode with warnings treated as errors, runs
51 parser tests, then invokes Emacs's real grammar compiler/installer in a
temporary configuration and runs 18 ERT integration tests. Tests cover syntax,
fontification, indentation, navigation, incremental error recovery, and grammar
installation choices. No user Emacs configuration is changed.

The `package-vc-install` recipe was additionally tested against a local Git URL:
package cloning, generated autoloads, grammar installation, and opening a
`.cssex` file all succeeded in a fresh Emacs 30.2 configuration.

The 37 CSS regression tests come from tree-sitter-css v0.23.2. Its PostCSS-only
case is excluded because CSSEx gives `@apply` its own syntax. The remaining 14
cases exercise CSSEx extensions, including recovery after incomplete input.

The grammar was also checked against every `.cssex` fixture in CSSEx commit
`e0f66dcccb32f45ea8d505a5d1088bdeacb1dc3f`.

## License and provenance

MIT. The CSS grammar, scanner foundation, highlight queries, and CSS corpus
come from [tree-sitter-css v0.23.2](https://github.com/tree-sitter/tree-sitter-css/tree/v0.23.2),
commit `c0d581e32d183a536731ed6c3a72758b27e20411`.
The vendored grammar is unmodified; CSSEx rules extend it from `grammar.js`.
The scanner and queries are adapted for CSSEx. Original MIT notices are retained.

`examples/upstream.cssex` is copied from CSSEx's
`test/files/originals_templates/test_1.cssex` at the commit above;
see `examples/LICENSE.cssex`. It is a syntax example; its referenced includes
are not shipped here. CSSEx-specific grammar and mode code were developed with
Codex (GPT-6) assistance.
