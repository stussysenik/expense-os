;;;; classify.lisp — Transaction classification pipeline
;;;;
;;;; Classification follows a three-stage waterfall:
;;;;   1. Merchant match  — exact merchant alias found in description
;;;;   2. Category pattern — generic substring pattern from the category tree
;;;;   3. Fallback         — assign :uncategorized
;;;;
;;;; Transactions are represented as alists (parsed from JSON).  After
;;;; classification, each transaction gets :category-id and :category-label
;;;; keys added.

(in-package #:expense-kernel/classify)

;;; --------------------------------------------------------------------------
;;; Internal: pattern-match against the category tree
;;; --------------------------------------------------------------------------

(defun match-category-pattern (description tree)
  "Walk the category TREE looking for a node whose any pattern substring
   matches the lowercased DESCRIPTION.  Returns the matching category-node
   or NIL."
  (let ((desc-lower (string-downcase description))
        (result nil))
    (walk-tree tree
               (lambda (node)
                 (unless result
                   (dolist (pat (category-node-patterns node))
                     (when (and (not result)
                                (search pat desc-lower))
                       (setf result node))))))
    result))

;;; --------------------------------------------------------------------------
;;; Public API
;;; --------------------------------------------------------------------------

(defun classify-transaction (txn category-tree merchants)
  "Classify a single transaction (an alist).
   Returns a new alist with :CATEGORY-ID (keyword) and :CATEGORY-LABEL (string) added.
   The description field is expected under the key :DESCRIPTION."
  (let* ((description (or (cdr (assoc :description txn)) ""))
         ;; Stage 1: merchant match
         (merchant (resolve-merchant description merchants))
         ;; Stage 2: category pattern match (only if no merchant)
         (cat-node (if merchant
                       (find-category category-tree
                                     (merchant-node-category-id merchant))
                       (match-category-pattern description category-tree)))
         ;; Stage 3: fallback
         (category-id (if cat-node
                          (category-node-id cat-node)
                          :uncategorized))
         (category-label (if cat-node
                             (category-node-label cat-node)
                             "Uncategorized")))
    ;; Return new alist with classification fields appended
    (append txn
            (list (cons :category-id category-id)
                  (cons :category-label category-label)
                  (cons :merchant-name (if merchant
                                           (merchant-node-name merchant)
                                           nil))))))

(defun classify-batch (transactions category-tree merchants)
  "Classify a list of transactions.  Returns a new list with each
   transaction alist augmented by :CATEGORY-ID and :CATEGORY-LABEL."
  (mapcar (lambda (txn)
            (classify-transaction txn category-tree merchants))
          transactions))
