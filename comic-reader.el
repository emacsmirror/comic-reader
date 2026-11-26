;;; comic-reader.el --- A comic reader mode.         -*- lexical-binding: t; -*-

;; Copyright (C) 2026  Erica Lina Qi (Zenie) <EricaLinaQi@posteo.com>

;; Author: Erica Lina Qi (Zenie) <EricaLinaQi@posteo.com> <erica@Abeille>
;; Package-Requires: ((emacs "29.1"))
;; Keywords: convenience, multimedia
;; URL: https://codeberg.org/ZeniesQis/
;; Version: 0.1
;; SPDX-License-Identifier: GPL-3.0-or-later
;; separator: -
;;

;; This program is free software; you can redistribute it and/or
;; modify it under the terms of the GNU General Public License as
;; published by the Free Software Foundation, either version 3 of
;; the License, or (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.
;; If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; Comic reader is a comic and Bande Dessinée reader for cbz and cbr
;; files. It is based on `Archive-mode' which knows how to open both
;; file types. Archive-mode can also show the contents, but it's behavior
;; is not ideal for a nice reading experience.

;; Comic reader adds side by side paging displayed with margins.
;;
;; There will likely be more features, like save last position, but
;; that remains to be seen.

;;; Code:

(require 'arc-mode)

(defvar comic-reader-pages
  "A list of page pairs to display.")

(defvar comic-reader-current-index 0
  "The current index in the pages list.")

(defvar comic-reader-last-index 0
  "The last index visited in the pages list.")

(defvar comic-reader-end-index 0
  "The last pages pair in the list, this will include the back cover.")

(defvar comic-reader-left-buffer-name "*comic-reader-left*"
  "The name of the left side page buffer.")

(defvar comic-reader-left-buffer nil
  "The left side page buffer.")

(defvar comic-reader-right-buffer-name "*comic-reader-right*"
  "The name of the right side page buffer.")

(defvar comic-reader-right-buffer nil
  "The right side page buffer.")

(defvar comic-reader-read-direction :left-to-right
  "Reader direction. :right-to-left or :left-to-right.
for BD or Manga.")

(defvar arc-mode-contents "?"
  "The contents of the archive.")

;; archive-files is the list of file-entry descriptors.
;; archive-get-descr aref with index to get the descriptor during
;; archive-extract.

;; (aref archive-files index)

;; The descr is where everything comes frome.

;; (descr (archive-get-descr))
;; (ename (archive--file-desc-ext-file-name descr))
;; (iname (archive--file-desc-int-file-name descr))

;; (archive-buffer (current-buffer))
;; (arcdir default-directory)
;; (archive (buffer-file-name))
;; (arcname (file-name-nondirectory archive))
;; (bufname (concat (file-name-nondirectory iname) " (" arcname ")"))
;; (extractor (archive-name "extract"))

;; (defsubst archive-name (suffix)
;;   (intern (concat "archive-" (symbol-name archive-subtype) "-" suffix)))

;; archive-subtype is set on mode init to the archive-type and is therefore
;; the way everything switches to the proper functionality of each archive.

;; (read-only-p (or archive-read-only
;;                  view-p
;;                  (string-match file-name-invalid-regexp ename)))
;; (arcfilename (expand-file-name (concat arcname ":" iname)))
;; (buffer (get-buffer bufname))
;; (just-created nil)
;; (file-name-coding archive-file-name-coding-system))

end of the let...

;; It might be, we can just call archive--extract-file
;; with the extractor, archive and ename...

;; archive-extract-entry and archive-extract-file are what we need.
;; and we work with the list of archive-files. It should be simpler
;; than what archive-mode is doing. we have two display buffers we
;; are reusing. We will always be using the same archive, arcname, and buffers.

(defun comic-reader-extract (descriptor buffer-name)
  "Extract the archive entry identified by DESCRIPTOR.

Descriptors are a list of files that are put into `archive-files'
variable when an archive is loaded. Comic reader then arranges the
`archive-files' into pairs of pages in `comic-reader-pages'. Displaying a pair of
pages is just a matter of switching to the correct buffers and calling
this function with the descriptor desired.

Extracts the entry into the active buffer.
  (interactive (list nil last-input-event) archive-mode)"
  (if event (posn-set-point (event-end event)))
  (let* ((view-p (eq other-window-p 'view))
         (ename (archive--file-desc-ext-file-name descriptor))
         (iname (archive--file-desc-int-file-name descriptor))
         (archive-buffer (current-buffer))
         (arcdir default-directory)

         ;; Need to get these and stash them on startup.
         (archive (buffer-file-name))   ;; <-----------------not good.

         (arcname (file-name-nondirectory archive))

         ;; we have bufnames. maybe it should be passed in.
         ;; we could dynamically name them after <file>-left, <file>-right.

         ;;(bufname (concat (file-name-nondirectory iname) " (" arcname ")"))

         ;; this builds the extractor name for the archive type.
         (extractor (archive-name "extract"))

         ;; Members with file names which aren't valid for the
         ;; underlying filesystem, are treated as read-only.
         (read-only-p (or archive-read-only
                          view-p
                          (string-match file-name-invalid-regexp ename)))

         (arcfilename (expand-file-name (concat arcname ":" iname)))

         ;; cool, we just pass our name in.
         (buffer (get-buffer buffer-name))

         (just-created nil)
         (file-name-coding archive-file-name-coding-system))

    ;; do the work.
    ;; check to see if it's remote.
    (or archive-remote
        (and (local-variable-p 'tar-archive-from-tar)
             (setq archive-remote tar-archive-from-tar)))

    ;; Make sure the buffer file name matches the arc-filename.
    ;; I think we don't need it.
    (if (and buffer
             (string= (buffer-file-name buffer) arcfilename))
        nil

      ;; don't need.
      (setq archive (archive-maybe-copy archive))
      (setq bufname (generate-new-buffer-name bufname))
      (setq buffer (get-buffer-create bufname))
      (setq just-created t)

      ;; lots of unecessary buffer stuff, probably.
      (with-current-buffer buffer
        (setq buffer-file-name arcfilename)
        (setq buffer-file-truename
              (abbreviate-file-name buffer-file-name))
        ;; Set the default-directory to the dir of the superior buffer.
        (setq default-directory arcdir)
        (setq-local archive-superior-buffer archive-buffer)
        (add-hook 'write-file-functions #'archive-write-file-member nil t)
        (setq archive-subfile-mode descr)
        (setq archive-file-name-coding-system file-name-coding)

        ;; Finally extract it.
        (if (and
             (null (archive--extract-file extractor archive ename))
             just-created)

            ;; Error handling.
            (progn
              (set-buffer-modified-p nil)
              (kill-buffer buffer))

          ;; Buffer stuff mostly. seems ok.
          ;; have to check each thing out.
          (archive-try-jka-compr)     ;Pretty ugly hack :-(
          (archive-set-buffer-as-visiting-file ename)
          (goto-char (point-min))
          (rename-buffer bufname)
          (setq buffer-read-only read-only-p)
          (setq buffer-undo-list nil)
          (set-buffer-modified-p nil)
          (setq buffer-saved-size (buffer-size))
          (normal-mode)


          ;; Just in case an archive occurs inside another archive.
          (when (derived-mode-p 'archive-mode)
            (setq archive-remote t)
            (if read-only-p (setq archive-read-only t))
            ;; We will write out the archive ourselves if it is
            ;; part of another archive.
            (remove-hook 'write-contents-functions #'archive-write-file t))
          (run-hooks 'archive-extract-hook)
          (if archive-read-only
              (message "Note: altering this archive is not implemented."))))
      (archive-maybe-update t))

    ;; more buffer manipulation. Need some of it maybe.
    ;; don't need view-p stuff.
    ;; I think we can switch to buffer as we wish.
    (or (not (buffer-name buffer))
        (cond
         (view-p
          (view-buffer buffer (and just-created 'kill-buffer-if-not-modified)))
         ((eq other-window-p 'display) (display-buffer buffer))
         (other-window-p (switch-to-buffer-other-window buffer))
         (t (switch-to-buffer buffer))))))

;; Archive mode behaves like a directory.
;; when an image is loaded from it, image-mode is the mode
;; the image will have.
;; Image mode next and previous requests the next alphabetic file
;; from the directory buffer it came from, which can be an archive.

;; Comic reader is specifically for .cbz and cbr files. I don't think
;; it needs to work for directories and what not

;; Comic-reader mode is basically archive-mode that reorganizes the file
;; descriptors into page pairs and then opens them as pairs into two
;; side by side buffers. These side by side buffers are in comic-reader-pages-mode
;; which is an image-mode which only knows how to communicate with
;; comic-reader for it's files. So next and previous etc, are stupid,
;; they only know comic-reader.

(define-derived-mode comic-reader-mode
  archive-mode
  "Comic-reader"
  "A comic book and Bande Dessinée reader mode.
For reading .cbz and .cbr files."

  (archive-mode)
  (comic-reader-initialize)
  ;; Create and load pager buffers.
  ;; Set mode to comic-reader-page-mode
  )

(define-derived-mode comic-reader-page-mode
  image-mode
  "Comic-reader-pages"
  "An image mode that shows 2 buffers at a time.
In order to display consecutive pages side by side.
For reading .cbz and .cbr files."
  )

(archive-mode)
(comic-reader-initialize)
;; Create and load pager buffers.
;; Set mode to comic-page-mode
)


(defun comic-reader-create-buffers ()
  "Create the two page buffers."
  (setq comic-reader-left-buffer
        (get-buffer-create comic-reader-left-buffer-name))
  (setq comic-reader-right-buffer
        (get-buffer-create comic-reader-right-buffer-name)))

(defun comic-reader-initialize ()
  "Initialize the mode.
Load the page list and create the page buffers."
  (comic-reader-load-images-into-pages)
  (comic-reader-create-buffers)
  (comic-reader-display-covers))

;; This is the place to load the last visited page...
(defun comic-reader-load-images-into-pages ()
  "Load the contents of the archive into a list of paired pages.
Puts the first and last images as the first pair in the list."
  ;; load the archive contents into our pages list.
  (let* ((covers (list (car arc-mode-contents)
                       (car (last arc-mode-contents))))
         (pages (append covers
                        (seq-split (cdr arc-mode-contents) 2))))

    (setq comic-reader-pages pages)
    (setq comic-reader-end-index (length comic-reader-pages))))

(defun comic-reader-load-page-buffers (index)
  "Load the pages at INDEX into the page buffers.")

(defun comic-reader-display-covers ()
  "Display the first page pair in the list."
  (comic-reader-display-pages 0))

(defun comic-reader-display-pages (&optional pages-index)
  "Display the pages pair at PAGES-INDEX.
Uses `comic-reader-current-index' by default."
  (let ((index (or pages-index comic-reader-current-index)))
    (when (not (= index comic-reader-current-index))
      (comic-reader-set-current index))
    (comic-reader-load-page-buffers index)))

(defun comic-reader-set-current (index)
  "Sets the current and last INDEX."
  (setq comic-reader-last-index comic-reader-current-index)
  (setq comic-reader-current-index index))

(defun comic-reader-next-page ()
  "When display the next two pages in the page list."
  (interactive)
  (comic-reader-display-pages (1+ comic-reader-current-index)))

(defun comic-reader-prev-page ()
  "When display the next two pages in the page list."
  (interactive)
  (comic-reader-display-pages (1- comic-reader-current-index)))

(defun comic-reader-goto-page (index)
  "Go to the pages at INDEX.
Sets the current-index accordingly"
  (comic-reader-set-current index)
  (comic-reader-display-pages))

(defun comic-reader-goto-beginning ()
  "Display the first two pages after the cover in the page list."
  (interactive)
  (comic-reader-goto-page 0))

(defun comic-reader-goto-end ()
  "When display the last two pages before the cover in the page list."
  (interactive)
  (comic-reader-goto-page comic-reader-last-index))

(defun comic-reader-quit ()
  "Quit and close all buffers."
  (interactive))

(provide 'comic-reader)
;;; comic-reader.el ends here
