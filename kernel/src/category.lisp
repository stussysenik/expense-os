;;;; category.lisp — Hierarchical category tree for expense classification
;;;;
;;;; Categories form a tree (e.g., Food & Drink → Groceries, Restaurants, …).
;;;; Each node carries a keyword :id, a human-readable label, an optional
;;;; parent-id, child nodes, and a list of lowercase substring patterns used
;;;; for fuzzy matching transaction descriptions.
;;;;
;;;; Key operations:
;;;;   find-category  — DFS lookup by keyword id
;;;;   walk-tree      — apply a visitor function to every node
;;;;   subtree-ids    — collect all keyword ids under a given node
;;;;   category-path  — ancestry path from root to a given id

(in-package #:expense-kernel/category)

;;; --------------------------------------------------------------------------
;;; Struct
;;; --------------------------------------------------------------------------

(defstruct category-node
  "A node in the hierarchical expense category tree.
   PATTERNS holds lowercase substrings; when any pattern appears inside a
   lowercased transaction description the transaction is assigned this category."
  (id nil :type keyword)
  (label "" :type string)
  (parent-id nil :type (or keyword null))
  (children nil :type list)
  (patterns nil :type list))

;;; --------------------------------------------------------------------------
;;; Traversal helpers
;;; --------------------------------------------------------------------------

(defun find-category (tree id)
  "Depth-first search for a category-node whose id matches ID.
   TREE is the root category-node.  Returns the matching node or NIL."
  (when (null tree)
    (return-from find-category nil))
  (when (eq (category-node-id tree) id)
    (return-from find-category tree))
  (dolist (child (category-node-children tree))
    (let ((result (find-category child id)))
      (when result
        (return-from find-category result)))))

(defun walk-tree (tree fn)
  "Apply FN to every category-node reachable from TREE (pre-order DFS).
   FN receives one argument: the current category-node."
  (when tree
    (funcall fn tree)
    (dolist (child (category-node-children tree))
      (walk-tree child fn))))

(defun subtree-ids (node)
  "Collect all keyword ids in the subtree rooted at NODE (including NODE itself)."
  (let ((ids '()))
    (walk-tree node (lambda (n)
                      (push (category-node-id n) ids)))
    (nreverse ids)))

(defun category-path (tree id)
  "Return the ancestry path from the root to the node with ID as a list of
   keywords, e.g. (:root :food-and-drink :food-groceries).
   Returns NIL if ID is not found in TREE."
  (labels ((search-path (node path)
             (let ((new-path (append path (list (category-node-id node)))))
               (when (eq (category-node-id node) id)
                 (return-from category-path new-path))
               (dolist (child (category-node-children node))
                 (search-path child new-path)))))
    (search-path tree '())
    nil))
