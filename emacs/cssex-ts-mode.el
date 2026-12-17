;;; cssex-ts-mode.el --- Tree-sitter support for CSSEx -*- lexical-binding: t; -*-

;; Author: CSSEx contributors
;; Assisted-by: Codex:GPT-6
;; Version: 0.1.2
;; Package-Requires: ((emacs "30.1"))
;; Keywords: languages, css, tree-sitter
;; URL: https://github.com/cocktail-ware/tree-siter-cssex
;; SPDX-License-Identifier: MIT

;;; Commentary:

;; Edit .cssex stylesheets with CSSEx-aware highlighting and indentation.
;; The first interactive visit offers to download and compile the grammar.
;; Git and a C compiler are needed to build it.  CSS editing remains available
;; if the grammar is unavailable or installation is declined.
;; Customize `cssex-ts-mode-grammar-install-policy' to disable prompting.

;;; Code:

(require 'css-mode)
(require 'treesit)
(require 'subr-x)

(defgroup cssex nil
  "Editing CSSEx stylesheets."
  :group 'languages
  :prefix "cssex-ts-mode-")

(defcustom cssex-ts-mode-indent-offset css-indent-offset
  "Number of spaces for each level of CSSEx indentation.
Defaults to `css-indent-offset' when this library is loaded."
  :type 'natnum
  :safe #'natnump
  :group 'cssex)

(defcustom cssex-ts-mode-grammar-source
  '(cssex "https://github.com/cocktail-ware/tree-siter-cssex" "main" "src")
  "Source recipe used to install the CSSEx grammar.
An existing entry in `treesit-language-source-alist' takes precedence.
See that variable for the recipe format."
  :type 'sexp
  :group 'cssex)

(define-obsolete-variable-alias 'cssex-ts-mode-install-grammar
  'cssex-ts-mode-grammar-install-policy "0.1.1")

(defcustom cssex-ts-mode-grammar-install-policy 'prompt
  "Whether to offer to install a missing CSSEx grammar.
When `prompt', ask once per Emacs session on an interactive mode activation.
When nil, leave installation to the user.  Batch mode never prompts.
Manual installation is available through `cssex-ts-mode-install-grammar'."
  :type '(choice (const :tag "Ask once per session" prompt)
                 (const :tag "Install manually" nil))
  :group 'cssex)

(defvar cssex-ts-mode--installation-attempted nil
  "Whether automatic grammar installation has been offered this session.")

;;;###autoload
(defun cssex-ts-mode-install-grammar ()
  "Download, compile, and install the CSSEx grammar.
Use `cssex-ts-mode-grammar-source' unless the user configured another source.
Git and a C compiler must be available.  Reactivate the mode after installing."
  (interactive)
  (unless (treesit-available-p)
    (user-error "This Emacs does not have Tree-sitter support"))
  (let ((treesit-language-source-alist
         (if (assq 'cssex treesit-language-source-alist)
             treesit-language-source-alist
           (cons cssex-ts-mode-grammar-source treesit-language-source-alist))))
    (treesit-install-language-grammar 'cssex))
  (unless (treesit-ready-p 'cssex t)
    (user-error "CSSEx grammar installation failed; see *Warnings*")))

(defun cssex-ts-mode--ensure-grammar ()
  "Return non-nil if the CSSEx grammar is ready, offering installation."
  (or (treesit-ready-p 'cssex t)
      (when (and (treesit-available-p)
                 (eq cssex-ts-mode-grammar-install-policy 'prompt)
                 (not noninteractive)
                 (not cssex-ts-mode--installation-attempted))
        (setq cssex-ts-mode--installation-attempted t)
        (when (y-or-n-p
               "CSSEx grammar missing. Download and compile it (requires Git and a C compiler)? ")
          (condition-case err
              (progn (cssex-ts-mode-install-grammar) t)
            (error
             (message "CSSEx: %s; using CSS editing" (error-message-string err))
             nil))))))

(defvar cssex-ts-mode--font-lock-settings
  (treesit-font-lock-rules
   :language 'cssex :feature 'comment
   '([(comment) (js_comment)] @font-lock-comment-face)
   :language 'cssex :feature 'string
   '((string_value) @font-lock-string-face
     (include_path) @font-lock-string-face)
   :language 'cssex :feature 'keyword
   '(["@include" "@expandable" "@apply" "@fn" "@fn::"
      "@media" "@supports" "@import" "@charset" "@namespace" "@keyframes"
      "$!" "$?" "$()" "$*!" "$*?" "$*()" "@!" "@?" "@()"
      "<$" "$>" "$::" "@::" "<%=" "<%" "%>" "end;" "->"]
     @font-lock-keyword-face
     (at_keyword) @font-lock-keyword-face)
   :language 'cssex :feature 'selector
   '([(tag_name) (class_name) (id_name) (nesting_selector)] @css-selector)
   :language 'cssex :feature 'property
   '((property_name) @css-property
     (feature_name) @font-lock-property-name-face)
   :language 'cssex :feature 'variable :override t
   '((variable_declaration name: (variable_name) @font-lock-variable-name-face)
     (assign_declaration name: (variable_name) @font-lock-variable-name-face)
     (interpolation name: (variable_name) @font-lock-variable-use-face)
     (variable_reference name: (variable_name) @font-lock-variable-use-face)
     (assign_reference name: (variable_name) @font-lock-variable-use-face)
     (expandable_reference name: (variable_name) @font-lock-type-face))
   :language 'cssex :feature 'function
   '((function_name) @font-lock-function-name-face
     (parameter) @font-lock-variable-name-face)
   :language 'cssex :feature 'constant
   '((plain_value) @font-lock-constant-face
     [(integer_value) (float_value)] @font-lock-number-face
     (unit) @font-lock-type-face
     (color_value) @font-lock-constant-face
     (important) @font-lock-builtin-face)
   :language 'cssex :feature 'bracket
   '(["{" "}" "(" ")" "[" "]"] @font-lock-bracket-face))
  "Tree-sitter font-lock rules for CSSEx.
Embedded Elixir bodies are opaque and are not fontified as CSS.")

(defun cssex-ts-mode--defun-name (node)
  "Return a navigation name for NODE."
  (treesit-node-text
   (or (treesit-node-child-by-field-name node "name")
       (treesit-node-child-by-field-name node "selector")
       (treesit-node-child node 0 t))
   t))

(defun cssex-ts-mode--opaque-line-p (node parent bol &rest _)
  "Return non-nil when NODE, PARENT, or BOL lies in embedded Elixir."
  (or (member (treesit-node-type node) '("assign_body" "function_body" "eex_body"))
      (member (treesit-node-type parent) '("assign_body" "function_body" "eex_body"))
      (member (treesit-node-type (treesit-node-at bol 'cssex))
              '("assign_body" "function_body" "eex_body"))))

;;;###autoload
(define-derived-mode cssex-ts-mode css-mode "CSSEx"
  "Major mode for CSSEx with Emacs Tree-sitter support.
Offer to install a missing grammar on first use.  If unavailable, keep
CSS editing.  Embedded Elixir bodies retain their existing indentation."
  (when (cssex-ts-mode--ensure-grammar)
    (treesit-parser-create 'cssex)
    (setq-local treesit-font-lock-settings cssex-ts-mode--font-lock-settings)
    (setq-local treesit-font-lock-feature-list
                '((comment keyword) (string selector property)
                  (variable function constant) (bracket)))
    (setq-local treesit-simple-indent-rules
                `((cssex
                   (cssex-ts-mode--opaque-line-p no-indent 0)
                   ((node-is "end;") parent-bol 0)
                   ((node-is "}") parent-bol 0)
                   ((node-is ")") parent-bol 0)
                   ((node-is "]") parent-bol 0)
                   ((parent-is "stylesheet") column-0 0)
                   ((parent-is "block") parent-bol cssex-ts-mode-indent-offset)
                   ((parent-is "keyframe_block_list") parent-bol cssex-ts-mode-indent-offset)
                   (no-node prev-line 0)
                   (catch-all parent-bol cssex-ts-mode-indent-offset))))
    (setq-local treesit-defun-type-regexp
                (rx bos (or "rule_set" "function_declaration" "expandable_statement") eos))
    (setq-local treesit-defun-name-function #'cssex-ts-mode--defun-name)
    (setq-local treesit-simple-imenu-settings
                '(("Selectors" "\\`rule_set\\'" nil cssex-ts-mode--defun-name)
                  ("Functions" "\\`function_declaration\\'" nil cssex-ts-mode--defun-name)
                  ("Expandables" "\\`expandable_statement\\'" nil cssex-ts-mode--defun-name)))
    (setq-local indent-tabs-mode nil)
    (setq-local tab-always-indent t)
    (treesit-major-mode-setup)))

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.cssex\\'" . cssex-ts-mode))

(provide 'cssex-ts-mode)
;;; cssex-ts-mode.el ends here
