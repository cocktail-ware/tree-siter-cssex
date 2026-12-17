;;; cssex-ts-mode-test.el --- CSSEx integration tests -*- lexical-binding: t; -*-
(require 'ert)
(require 'cl-lib)
(require 'cssex-ts-mode)

(defconst cssex-test--root
  (expand-file-name "../.." (file-name-directory (or load-file-name buffer-file-name))))

(defmacro cssex-test--with-buffer (source &rest body)
  (declare (indent 1))
  `(with-temp-buffer
     (insert ,source)
     (let ((cssex-ts-mode-grammar-install-policy nil)) (cssex-ts-mode))
     ,@body))

(ert-deftest cssex-mode-activates-with-own-parser ()
  (cssex-test--with-buffer "$!color red;\n.foo { color: <$color$>; }\n"
    (should (derived-mode-p 'css-mode))
    (should (eq (treesit-parser-language (car (treesit-parser-list))) 'cssex))
    (should-not (treesit-node-check (treesit-buffer-root-node 'cssex) 'has-error))))

(ert-deftest cssex-file-extension-activates-mode ()
  (let ((cssex-ts-mode-grammar-install-policy nil))
    (with-temp-buffer
      (setq buffer-file-name "/tmp/example.cssex")
      (set-auto-mode)
      (should (eq major-mode 'cssex-ts-mode)))))

(ert-deftest cssex-font-lock-understands-variables-in-strings ()
  (cssex-test--with-buffer "$!color red;\n.foo { content: \"hello <$color$>\"; // comment\n}\n"
    (font-lock-ensure)
    (goto-char (point-min))
    (search-forward "color")
    (should (eq (get-text-property (1- (point)) 'face) 'font-lock-variable-name-face))
    (search-forward "hello")
    (should (eq (get-text-property (1- (point)) 'face) 'font-lock-string-face))
    (search-forward "color")
    (should (eq (get-text-property (1- (point)) 'face) 'font-lock-variable-use-face))
    (search-forward "comment")
    (should (eq (get-text-property (1- (point)) 'face) 'font-lock-comment-face))))

(ert-deftest cssex-nested-indentation ()
  (cssex-test--with-buffer ".button {\ncolor: red;\n&:hover {\ncolor: blue;\n}\n}\n"
    (indent-region (point-min) (point-max))
    (should (equal (buffer-string)
                   ".button {\n    color: red;\n    &:hover {\n        color: blue;\n    }\n}\n"))))

(ert-deftest cssex-embedded-elixir-keeps-indentation ()
  (let ((source "@!colors %{\n    a: \"red\",\n      b: \"blue\"\n};\n@fn f(x) ->\n    %{x: x}\nend;\n<%= for x <- [1] do\n      x\nend %>\n"))
    (cssex-test--with-buffer source
      (indent-region (point-min) (point-max))
      (should (equal source (buffer-string))))))

(ert-deftest cssex-imenu-and-defun-navigation ()
  (cssex-test--with-buffer "@fn paint(x) ->\n x\nend;\n@expandable .utility { color: red; }\n.foo { color: blue; }\n"
    (let ((index (treesit-simple-imenu)))
      (should (assoc "paint" (cdr (assoc "Functions" index))))
      (should (assoc ".utility" (cdr (assoc "Expandables" index))))
      (should (assoc ".foo" (cdr (assoc "Selectors" index)))))
    (goto-char (point-max))
    (beginning-of-defun)
    (should (looking-at-p "\\.foo"))))

(ert-deftest cssex-incremental-interpolation-recovery ()
  (cssex-test--with-buffer ".bad { color: <$missing; }\n.good { color: blue; }\n"
    (should (treesit-node-check (treesit-buffer-root-node 'cssex) 'has-error))
    (goto-char (point-min))
    (search-forward "missing")
    (insert "$>")
    (should-not (treesit-node-check (treesit-buffer-root-node 'cssex) 'has-error))
    (should (= (length (treesit-query-capture
                       (treesit-buffer-root-node 'cssex) '((rule_set) @rule))) 2))))

(ert-deftest cssex-example-parses ()
  (cssex-test--with-buffer
      (with-temp-buffer
        (insert-file-contents (expand-file-name "examples/upstream.cssex" cssex-test--root))
        (buffer-string))
    (should-not (treesit-node-check (treesit-buffer-root-node 'cssex) 'has-error))))

(ert-deftest cssex-declined-install-only-prompts-once ()
  (let ((noninteractive nil)
        (cssex-ts-mode-grammar-install-policy 'prompt)
        (cssex-ts-mode--installation-attempted nil)
        (prompts 0))
    (cl-letf (((symbol-function 'treesit-ready-p) (lambda (&rest _) nil))
              ((symbol-function 'y-or-n-p) (lambda (&rest _) (cl-incf prompts) nil)))
      (should-not (cssex-ts-mode--ensure-grammar))
      (should-not (cssex-ts-mode--ensure-grammar))
      (should (= prompts 1)))))

(ert-deftest cssex-accepted-install ()
  (let ((noninteractive nil)
        (cssex-ts-mode-grammar-install-policy 'prompt)
        (cssex-ts-mode--installation-attempted nil)
        (installed nil))
    (cl-letf (((symbol-function 'treesit-ready-p) (lambda (&rest _) installed))
              ((symbol-function 'y-or-n-p) (lambda (&rest _) t))
              ((symbol-function 'cssex-ts-mode-install-grammar) (lambda () (setq installed t))))
      (should (cssex-ts-mode--ensure-grammar))
      (should installed))))

(ert-deftest cssex-failed-install-keeps-css-editing ()
  (let ((noninteractive nil)
        (cssex-ts-mode-grammar-install-policy 'prompt)
        (cssex-ts-mode--installation-attempted nil))
    (cl-letf (((symbol-function 'treesit-ready-p) (lambda (&rest _) nil))
              ((symbol-function 'y-or-n-p) (lambda (&rest _) t))
              ((symbol-function 'cssex-ts-mode-install-grammar) (lambda () (error "Build failed"))))
      (with-temp-buffer
        (cssex-ts-mode)
        (should (derived-mode-p 'css-mode))
        (should-not (treesit-parser-list))))))

(ert-deftest cssex-batch-and-disabled-prompt-never-ask ()
  (cl-letf (((symbol-function 'treesit-ready-p) (lambda (&rest _) nil))
            ((symbol-function 'y-or-n-p) (lambda (&rest _) (ert-fail "Unexpected prompt"))))
    (let ((noninteractive t) (cssex-ts-mode--installation-attempted nil))
      (should-not (cssex-ts-mode--ensure-grammar)))
    (let ((noninteractive nil) (cssex-ts-mode-grammar-install-policy nil)
          (cssex-ts-mode--installation-attempted nil))
      (should-not (cssex-ts-mode--ensure-grammar)))))

(ert-deftest cssex-installer-preserves-user-source ()
  (let* ((recipe '(cssex "/user/chosen/repository" "stable" "src"))
         (treesit-language-source-alist (list recipe))
         seen)
    (cl-letf (((symbol-function 'treesit-install-language-grammar)
               (lambda (lang &rest _) (setq seen (assq lang treesit-language-source-alist))))
              ((symbol-function 'treesit-ready-p) (lambda (&rest _) t)))
      (cssex-ts-mode-install-grammar)
      (should (equal seen recipe))
      (should (equal treesit-language-source-alist (list recipe))))))

(ert-deftest cssex-install-setting-retains-legacy-compatibility ()
  (let ((cssex-ts-mode-grammar-install-policy 'prompt))
    (set 'cssex-ts-mode-install-grammar nil)
    (should-not cssex-ts-mode-grammar-install-policy)
    (should (commandp 'cssex-ts-mode-install-grammar))))

(ert-deftest cssex-tab-reindents-after-function-statements ()
  ;; Exercise the actual TAB command with the global option set to insert tabs.
  ;; Check both a complete file and the unfinished block seen while editing.
  (dolist (closing '("" "}\n"))
    (let ((tab-always-indent nil))
      (cssex-test--with-buffer
          (concat ".landing-box {\n"
                  "    @fn::enforce_size(width, 100%);\n"
                  "    @fn::enforce_size(height, 100dvh);\n\n"
                  "\tdisplay: flex;\n" closing)
        (should tab-always-indent)
        (font-lock-ensure)
        (goto-char (point-min))
        (search-forward "display")
        (should (eq (get-text-property (1- (point)) 'face) 'css-property))
        (search-forward "flex")
        (should (eq (get-text-property (1- (point)) 'face) 'font-lock-constant-face))
        (dotimes (_ 2)
          (call-interactively (key-binding (kbd "TAB")))
          (should (equal (buffer-substring-no-properties
                          (line-beginning-position) (line-end-position))
                         "    display: flex;")))))))

(ert-deftest cssex-custom-indentation-offset ()
  (let ((cssex-ts-mode-indent-offset 2))
    (cssex-test--with-buffer ".box {\ndisplay: flex;\n}\n"
      (indent-region (point-min) (point-max))
      (should (equal (buffer-substring-no-properties (point-min) (point-max))
                     ".box {\n  display: flex;\n}\n")))))

(ert-deftest cssex-tab-indents-a-new-line-after-function-call ()
  (cssex-test--with-buffer ".box {\n    @fn::enforce_size(width, 100%);\n\n}\n"
    (goto-char (point-min))
    (forward-line 2)
    (call-interactively (key-binding (kbd "TAB")))
    (should (= (current-column) 4))))

(ert-deftest cssex-nested-selectors-with-trailing-combinators ()
  (cssex-test--with-buffer
      ".box {\n&.corner-big > {\n.child {\ndisplay: flex;\n}\n}\n}\n"
    (should-not (treesit-node-check (treesit-buffer-root-node 'cssex) 'has-error))
    (indent-region (point-min) (point-max))
    (should (equal (buffer-substring-no-properties (point-min) (point-max))
                   ".box {\n    &.corner-big > {\n        .child {\n            display: flex;\n        }\n    }\n}\n"))))
