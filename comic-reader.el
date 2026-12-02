;;; comic-reader.el --- A comic reader mode         -*- lexical-binding: t; -*-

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

;; As I have increased my understanding of how Archive-mode and Image-mode
;; work together, I think this can be simplified. What is really needed
;; is a comic-reader mode that does almost nothing, except hold that
;; context in an Archive-mode. Then an image mode, that will ask for
;; and display two images at a time and keeping them paired properly
;; for a two page view. It should reuse it's two buffers. I think,
;; but that is not how the mechanism works. It does at least seem
;; to kill the old buffers. Maybe I should just let it. and somehow
;; keep track of right and left, or first and second...

;; I guess that'll be the first refactor once this is mostly working.
;; It'll probably mostly be deleting things.

;; One problem with the way next image works is that no one really
;; keeps track of the position. It's all by regular expression.
;; find the current file in the list, and move forward or back
;; so many entries. Kill the display buffer and create a new one.
;; It could be done, but I think it could be a poor experience.
;; comic reader is specifically for cbz and cbr files. maybe it would
;; be nice to display 2 consecutive images from a dired, or tar file,
;; but thats not the same as reading a book. Especially not a graphic
;; novel where alignment and matching of pages is really important.

;; One thing I think could be nice is to populate imenu or speedbar
;; so that a list of pages could be displayed to the side.

;;; Code:

(require 'arc-mode)
(require 'image-mode)

(defvar comic-reader-pages
  "A list of page pairs to display.")

(defvar comic-reader-current-index 0
  "The current index in the pages list.")

(defvar comic-reader-last-index 0
  "The last index visited in the pages list.")

(defvar comic-reader-end-index 0
  "The last index, this will be the back cover.")

(defvar comic-reader-archive-buffer nil
  "The buffer of the archive and all the local variables we need.")

(defvar comic-reader-archive-buffer-name nil
  "The name of the archive buffer.")

(defvar comic-reader-page-archive-buffer nil
  "The archive buffer for the pages. Set locally in each page buffer.
This allows the use the archive buffer for it's local functionality.
It fulfills the same function as the `archive-mode's superior buffer in
more normal circumstances.")

(defvar comic-reader-left-buffer-name-fmt "*comic-reader-left-%s*"
  "The string format to name the left side page buffer.")

(defvar comic-reader-left-buffer-name nil
  "The name of the left side page buffer.")

(defvar comic-reader-left-buffer nil
  "The left side page buffer.")

(defvar comic-reader-right-buffer-name-fmt "*comic-reader-right-%s*"
  "The string format to name the right side page buffer.")

(defvar comic-reader-right-buffer-name nil
  "The name of the right side page buffer.")

(defvar comic-reader-right-buffer nil
  "The right side page buffer.")

(defvar comic-reader-left-page-left-margin 10
  "The margin on the outside edge of the left page buffer.")

(defvar comic-reader-right-page-right-margin 10
  "The margin on the outside edge of the right page buffer.")

(defvar comic-reader-page-image-name nil
  "This is a local variable in the page buffers holding the image file
name.")

;; Not sure how this is going to work yet. Need to
;; figure it out first. Lots of Manga is still read from
;; front to back, it's just the open pages that are read
;; right to left.
(defvar comic-reader-read-direction :left-to-right
  "Reader direction. :right-to-left or :left-to-right.
for BD or Manga.")

(defvar comic-reader-archive-file-name nil
  "The filename associated with the archive buffer.")

(defvar comic-reader-page-offset nil
  "Shifts the page index to be even instead of odd. This allows
for proper viewing if the archive has misaligned or missing
pages such that the left and right pages are not properly matched.
Can be toggled interactively.")

(defvar comic-reader-left-page-alist
  '(
    ;; "\\*comic-reader-right.*\\*"

    (display-buffer-reuse-window
     display-buffer-in-previous-window
     display-buffer-in-direction)

    ;; (window-height . (lambda (win) (fit-window-to-buffer
    ;;                            win
    ;;                            (floor (frame-height) 3)
    ;;                            (floor (frame-height) 4))))

    ;; (side . left)
    (direction . left)
    ;; (window-height . 1)
    ;; (window-width .  1.0)
    ;; (window-parameters . ((split-window . #'ignore)))
    )
  "A display-alist to control the placement and size of the
the left-page buffer window. The buffer is displayed with
the function `display-buffer-in-direction'.")

(defvar comic-reader-right-page-alist
  '(
    ;; "\\*comic-reader-right.*\\*"

    (display-buffer-reuse-window
     display-buffer-in-previous-window
     display-buffer-in-direction)

    ;; (window-height . (lambda (win) (fit-window-to-buffer
    ;;                            win
    ;;                            (floor (frame-height) 3)
    ;;                            (floor (frame-height) 4))))

    ;;(side . right)
    (direction . right)
    ;;(window-height . 1)
    ;;(window-width .  1)
    ;;(window-parameters . ((split-window . #'ignore)))
    )
  "A display-alist to control the placement and size of the
the right-page buffer window. The buffer is displayed with
the function `display-buffer-in-direction'.")

;; archive-files is the list of file-entry descriptors.
;; archive-get-descr aref with index to get the descriptor during
;; archive-extract.

;; (aref archive-files index)

;; The descriptors are for each file in the archive.

;; archive-extract-entry and archive-extract-file are what we need.
;; and we work with the list of archive-files. It should be simpler
;; than what archive-mode is doing. we have two display buffers we
;; are reusing. We will always be using the same archive, arcname, and buffers.

;; We are short circuiting the connection between the image and the archive.
;; we have the list of descriptors, and we over-ride the next and prev of
;; image-mode with our own. So archive-next-file-displayer is never used.
;; we just go to the next index and call this function.

;; This is the monster. Based on arc-mode-extract-file
(defun comic-reader-extract (descriptor buffer-name)
  "Extract the archive entry identified by DESCRIPTOR into BUFFER-NAME.

The descriptor is a file descriptor from `archive-files'.
The BUFFER-NAME is the target buffer for the image to be inserted.

`Archive-files' is a list of Descriptors describing the files in the
archive."

  (let* ((ename (archive--file-desc-ext-file-name descriptor))
         (iname (archive--file-desc-int-file-name descriptor))
         ;; ;; What to do here. Do we have the archive buffer?
         ;; We shouldn't need it. We passed in the descriptor.
         ;; The target buffer needs it. But we put it there when
         ;; we created it and we reuse them.
         ;; (archive-buffer (current-buffer))

         (arcdir default-directory)

         ;; We know our archive name.
         (archive comic-reader-archive-file-name)

         (arcname (file-name-nondirectory archive))

         ;;(bufname (concat (file-name-nondirectory iname) " (" arcname ")"))

         ;; this builds the extractor function name for the archive type.
         (extractor (archive-name "extract"))

         ;; Members with file names which aren't valid for the
         ;; underlying filesystem, are treated as read-only.
         (read-only-p (or archive-read-only
                          (string-match file-name-invalid-regexp ename))))

    ;; do the work.
    ;; check to see if it's remote.
    (or archive-remote
        (and (local-variable-p 'tar-archive-from-tar)
             (setq archive-remote tar-archive-from-tar)))

    ;; Put it in our left or right buffer.
    (with-current-buffer buffer-name
      ;; (setq default-directory arcdir)

      ;; Image buffers have read-only properties.
      ;; This was tricky to find. I might be cheating
      ;; It is so we can reuse the same two buffers.
      (let ((inhibit-read-only t)) (erase-buffer))


      ;; Finally extract it.
      (if (null (archive--extract-file extractor archive ename))

          ;; Error handling. I don't know if this makes sense at the
          ;; moment. It might be that we can take step back and
          ;; integrate with archive mode more properly. Then we
          ;; can let it do more work, and allow us to have archives
          ;; of comics that we could recursively browse.

          (progn
            (set-buffer-modified-p nil)
            ;; dont kill our page buffer.
            ;;(kill-buffer buffer))

            ;; It's going to try to uncompress the entry
            ;; and load it. An archive in the archive.

            ;; This is for automatic-compression mode.
            ;; If a file in an archive is compressed
            ;; this uncopresses it. I don't think this applies
            ;; to image files but I could be wrong.
            ;; I suppose it doesn't hurt to leave it here.
            ;;------------------------------------------------
            (archive-try-jka-compr)     ;Pretty ugly hack :-(
            (archive-set-buffer-as-visiting-file ename)
            (goto-char (point-min))
            ;; (rename-buffer bufname)  We don't want that.
            ;;(setq buffer-ead-only read-only-p)
            (setq buffer-undo-list nil)
            (set-buffer-modified-p nil)
            (setq buffer-saved-size (buffer-size)))

        ;; We don't want normal mode. We need comic-reader-page-mode
        (comic-reader-page-mode)
        ;; do this after the mode or it gets wiped.
        ;; give it it's name so it knows who it is.
        (setq-local comic-reader-page-image-name (string-replace "/" "-" ename)))
      (archive-maybe-update t))))

;; Archive mode behaves like a directory.
;; when an image is loaded from it, image-mode is the mode
;; the image will have.
;; Image mode next and previous requests the next alphabetic file
;; from the directory buffer it came from, which can be an archive.
;; It can do this because it is given a superior-buffer which is the
;; the archive buffer.

;; Comic reader is specifically for .cbz and cbr files. I don't think
;; it needs to work for directories and what not

;; If we could just pass in an index and target buffer for the file we
;; wanted, that could eliminate a lot if this up here. I think that
;; could be simpler. Or maybe it is exactly the same... Still
;; getting to know this thing with no comments or docstrings.
;; Learning more about how image mode works would help.

(add-to-list 'auto-mode-alist '("\\.\\(cbr\\)\\'" . comic-reader-mode))
(add-to-list 'auto-mode-alist '("\\.\\(cbz\\)\\'" . comic-reader-mode))

(define-derived-mode comic-reader-mode
  archive-mode
  "comic-reader"
  "A comic book, manga, and Bande Dessinée reader mode.
For reading .cbz and .cbr files."
  (comic-reader-initialize))

;; I was hoping this would tell Meow to switch to motion state.
;; But it doesn't actually do that in archive-mode either.
;; I've entered an issue on meow to find out what to do for proper detection.
;; I scoured the source and haven't found the switch yet.
;; It doesn't hurt to do this no matter.

;; Archive mode is a bit bizarre. So we have to do this.
;; Comic reader mode is suitable only for specially formatted data.
(put 'comic-reader-mode 'mode-class 'special)


;; Need a keymap with quit and open to visit pages.
;; just in case someone ends up in the comic-reader buffer.
(define-keymap :keymap comic-reader-mode-map
  "q" #'comic-reader-quit
  "c" #'comic-reader-open-pages)

(define-derived-mode comic-reader-page-mode
  image-mode
  "comic-reader-page"
  "An image mode for use with comic reader mode.
In order to display consecutive pages side by side.
For reading .cbz and .cbr files.")

(define-keymap :keymap comic-reader-page-mode-map
  "n" #'comic-reader-page-next
  "p" #'comic-reader-page-prev
  "j b" #'comic-reader-page-goto-beginning
  "j e" #'comic-reader-page-goto-end
  "j g" #'comic-reader-page-goto
  "q" #'comic-reader-page-quit
  "C-c C-o" #'comic-reader-page-toggle-page-offset
  "w" #'comic-reader-page-save-as
  ;;"w" nil
  "m" nil
  "u" nil)

(defun comic-reader-create-buffers ()
  "Create the two page buffers.
Sets their margins. Also sets the archive-buffer so that the image
buffer can ask the comic-reader to do things like paging. This is the
equivalent to Archive-mode's superior buffer variable."

  (when (not (get-buffer comic-reader-left-buffer-name))
    (setq comic-reader-left-buffer
          (get-buffer-create comic-reader-left-buffer-name)))
  (when (not (get-buffer comic-reader-right-buffer-name))
    (setq comic-reader-right-buffer
          (get-buffer-create comic-reader-right-buffer-name))))

(defun comic-reader-set-buffers-local ()
  "Set the needed local vars in the two page buffers.
Sets their margins. Also sets the archive-buffer so that the image
buffer can ask the comic-reader to do things like paging. This is the
equivalent to Archive-mode's superior buffer variable.

This has to be done late, otherwise they will get erased."
  ;; Hopefully we can set the margins and the images
  ;; will resize accordingly. Then it can just be a setting.

  ;; Have to get a local var so we can put it
  ;; in the other buffers.
  (let ((arc-buffer comic-reader-archive-buffer))
    (with-current-buffer comic-reader-left-buffer
      (setq-local left-margin-width 20
                  right-margin-width 0
                  comic-reader-page-archive-buffer arc-buffer))

    (with-current-buffer comic-reader-right-buffer
      (setq-local left-margin-width 0
                  right-margin-width 20
                  comic-reader-page-archive-buffer arc-buffer))))

(defun comic-reader-initialize ()
  "Initialize the mode.
Keeping track of everything that will be needed.

Create the page buffers and display the covers."

  (setq-local comic-reader-archive-file-name (buffer-file-name)
              comic-reader-archive-name (file-name-nondirectory
                             comic-reader-archive-file-name)
              comic-reader-archive-buffer (current-buffer)
              comic-reader-buffer-name (buffer-name (current-buffer))
              comic-reader-end-index (1- (length archive-files))
              comic-reader-left-buffer-name
              (format comic-reader-left-buffer-name-fmt
                      comic-reader-archive-name)
              comic-reader-right-buffer-name
              (format comic-reader-right-buffer-name-fmt
                      comic-reader-archive-name))

  (comic-reader-create-buffers)
  (comic-reader-display-covers))

(defun comic-reader-load-page-buffers (index)
  "Load the pages at INDEX into the page buffers.

The index passed in should be normalized to be zero or odd. It will
be the page index for the left side.

We pass the buffer-names for extract to put the images because all of
this data is local to the current archive buffer."

  (let* ( (right-page-index (if (= index 0)
                                comic-reader-end-index
                              (1+ index)))
          ;; If we went past the back cover, show the front.
          (right-page-index (if (> right-page-index comic-reader-end-index) 0
                              right-page-index))

          (left-descriptor (aref archive-files index))
          (right-descriptor (aref archive-files right-page-index)))

    (comic-reader-extract left-descriptor (buffer-name comic-reader-left-buffer))
    (comic-reader-extract right-descriptor (buffer-name comic-reader-right-buffer))
    ;; set the margins and the archive-buffer name.
    (comic-reader-set-buffers-local)
    ;; display the buffers
    (display-buffer-in-direction comic-reader-right-buffer comic-reader-right-page-alist)
    ;; (display-buffer-in-direction comic-reader-left-buffer comic-reader-left-page-alist)
    (switch-to-buffer comic-reader-left-buffer nil t)))

(defun comic-reader-display-covers ()
  "Display the first page pair in the list."
  (comic-reader-display-pages 0))

;; This could be wrong, depending on where the pages start.
;; If the inside of the covers are there, it's all good.
;; but what if it needs to be shifted one page to the left or
;; right?.  Need to provide a way to do that.

(defun comic-reader-normalize-index (index)
  "Normalize INDEX to be 0 or odd.
Index refers to the page displayed on the left.
So it should be 0 or odd."
  (let* ((index (if (> index comic-reader-end-index)
                    comic-reader-end-index
                  index))

         ;; wrap around at ends.
         (index (if (= index comic-reader-end-index) 0 index))
         (index (if (< index 0) (- comic-reader-end-index 2) index)))
    index))

(defun comic-reader-display-pages (&optional pages-index)
  "Display the pages pair at PAGES-INDEX.
Uses `comic-reader-current-index' by default."
  (let ((index (comic-reader-normalize-index
                (or pages-index
                    comic-reader-current-index))))
    (when (not (= index comic-reader-current-index))
      (comic-reader-set-current index))
    (comic-reader-load-page-buffers index)))

(defun comic-reader-set-current (index)
  "Sets the current and last INDEX."
  (setq comic-reader-last-index comic-reader-current-index)
  (setq comic-reader-current-index index))


;;-------------------------------- Keybind functions.

(defun comic-reader-open-pages ()
  "From the comic-reader-mode buffer, show the pages of the current position.
Creates the buffers if they don't exist already."
  (let ((index (comic-reader-normalize-index (archive-get-lineno))))
    (comic-reader-create-buffers)
    (comic-reader-load-page-buffers index)))


;; open should kill any page buffers it has and start
;; over from scratch with the current file.
(defun comic-reader-open (index)
  "Open the pages corresponding to index.

Kills the current pages buffers and loads the new
pages corresponding to the file descriptor at index"
  nil)

(defun comic-reader-toggle-page-offset ()
  "Turn the page-offset value on and off.
For when odd pages on the left isn't matching
up with the pages on the right."
  (interactive)
  (setq-local comic-reader-page-offset (not comic-reader-page-offset))
  (comic-reader-set-current (if comic-reader-page-offset (1- comic-reader-current-index)
                  (1+ comic-reader-current-index)))
  (comic-reader-display-pages))

;; These are not necessary, they could be combined into
;; the pages functions. But if we ever want to have
;; a three pane system. These would allow it all
;; to work from a list of contents...

(defun comic-reader-next ()
  "Display the next two pages in the page list."
  (interactive)
  (comic-reader-display-pages (if (= 0 comic-reader-current-index) 1
                    (+ 2 comic-reader-current-index ))))

(defun comic-reader-prev ()
  "Display the next two pages in the page list."
  (interactive)
  (comic-reader-display-pages (if (= comic-reader-current-index 1) 0
                    (- comic-reader-current-index 2))))

(defun comic-reader-goto (index)
  "Go to the pages at INDEX.
Sets the current-index accordingly"
  (interactive "n goto page: ")
  (comic-reader-set-current (comic-reader-normalize-index index))
  (comic-reader-display-pages))

(defun comic-reader-goto-beginning ()
  "Display the first two pages after the cover in the page list."
  (interactive)
  (comic-reader-goto-page 1))

(defun comic-reader-goto-end ()
  "Display the last two pages in the page list."
  (interactive)
  (comic-reader-goto-page comic-reader-last-index))

(defun comic-reader-quit ()
  "Quit and close all buffers and their windows."
  (interactive)
  (when (get-buffer comic-reader-left-buffer-name)
    (with-current-buffer comic-reader-left-buffer
      (kill-buffer-and-window)))
  ;; These two had the same window from find or dired...
  (when (get-buffer comic-reader-right-buffer-name)
    (kill-buffer comic-reader-right-buffer))
  (kill-buffer (current-buffer)))

;; For pages-mode.
;; These need to use with-current-buffer using the archive buffer.

(defun comic-reader-page-save-as ()
  "Save the current image as a file."
  (interactive)
  (let* ((name (read-file-name
                "Save as: " nil
                comic-reader-page-image-name
                'confirm
                comic-reader-page-image-name)))
    (mark-whole-buffer)
    (write-region nil nil name)))

(defun comic-reader-page-toggle-page-offset ()
  "Turn the page-offset value on and off.
For when odd pages on the left isn't matching
up with the pages on the right."
  (interactive)
  (with-current-buffer comic-reader-page-archive-buffer
    (comic-reader-toggle-page-offset)))

(defun comic-reader-page-next ()
  "Display the next two pages in the page list."
  (interactive)
  (with-current-buffer comic-reader-page-archive-buffer
    (comic-reader-next)))

(defun comic-reader-page-prev ()
  "Display the next two pages in the page list."
  (interactive)
  (with-current-buffer comic-reader-page-archive-buffer
    (comic-reader-prev)))

(defun comic-reader-page-goto (index)
  "Go to the pages at INDEX.
Sets the current-index accordingly"
  (interactive "n goto page: ")
  (with-current-buffer comic-reader-page-archive-buffer
    (comic-reader-goto index)))

(defun comic-reader-page-goto-beginning ()
  "Display the first two pages after the cover in the page list."
  (interactive)
  (with-current-buffer comic-reader-page-archive-buffer
    (comic-reader-goto-beginning)))

(defun comic-reader-page-goto-end ()
  "Display the last two pages in the page list."
  (interactive)
  (with-current-buffer comic-reader-page-archive-buffer
    (comic-reader-goto-end)))

(defun comic-reader-page-quit ()
  "Quit and close all buffers."
  (interactive)
  (with-current-buffer comic-reader-page-archive-buffer
    (with-current-buffer comic-reader-left-buffer
      (kill-buffer-and-window))
    ;; These two had the same window from find or dired...
    (kill-buffer comic-reader-right-buffer)
    ;; kill the archive/comic-reader buffer.
    (kill-buffer comic-reader-buffer-name)))

(provide 'comic-reader)
;;; comic-reader.el ends here
