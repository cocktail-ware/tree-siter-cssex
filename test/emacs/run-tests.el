;;; run-tests.el --- Test installation in an isolated Emacs -*- lexical-binding: t; -*-
(require 'cl-lib)
(require 'treesit)
(require 'cssex-ts-mode)

(defconst cssex-test-runner--root
  (expand-file-name "../.." (file-name-directory (or load-file-name buffer-file-name))))

(let* ((exit-status 0)
       (test-home (make-temp-file "cssex-emacs-test-" t))
       (user-emacs-directory (file-name-as-directory test-home))
       (treesit-extra-load-path (list (expand-file-name "tree-sitter" test-home)))
       (treesit-language-source-alist nil)
       (cssex-ts-mode-grammar-source (list 'cssex cssex-test-runner--root nil "src")))
  (unwind-protect
      (progn
        ;; Exercise Emacs's actual compiler/installer, not a prebuilt library.
        (cssex-ts-mode-install-grammar)
        (unless (treesit-ready-p 'cssex t) (error "Grammar installation failed"))
        (load (expand-file-name "test/emacs/cssex-ts-mode-test.el" cssex-test-runner--root) nil t)
        (let ((stats (ert-run-tests-batch)))
          (setq exit-status (if (zerop (ert-stats-completed-unexpected stats)) 0 1))))
    (delete-directory test-home t))
  (kill-emacs exit-status))
