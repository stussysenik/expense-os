;;;; merchant.lisp — Merchant pattern matching for transaction descriptions
;;;;
;;;; A merchant-node maps a known merchant (e.g., "Albert") to a category
;;;; via a list of lowercase alias substrings.  resolve-merchant scans a
;;;; transaction description against all known merchants and returns the
;;;; first match, enabling precise classification before falling back to
;;;; generic category-pattern matching.

(in-package #:expense-kernel/merchant)

;;; --------------------------------------------------------------------------
;;; Struct
;;; --------------------------------------------------------------------------

(defstruct merchant-node
  "Represents a known merchant with one or more lowercase alias substrings.
   CATEGORY-ID links the merchant to a leaf in the category tree."
  (id nil :type keyword)
  (name "" :type string)
  (category-id nil :type keyword)
  (aliases nil :type list))

;;; --------------------------------------------------------------------------
;;; Resolution
;;; --------------------------------------------------------------------------

(defun resolve-merchant (description merchants)
  "Match DESCRIPTION against MERCHANTS by substring search.
   DESCRIPTION is the raw transaction description string.
   MERCHANTS is a list of merchant-node structs.
   Returns the first merchant-node whose any alias appears as a substring
   inside (string-downcase description), or NIL if nothing matches."
  (let ((desc-lower (string-downcase description)))
    (dolist (merchant merchants)
      (dolist (alias (merchant-node-aliases merchant))
        (when (search alias desc-lower)
          (return-from resolve-merchant merchant))))))
