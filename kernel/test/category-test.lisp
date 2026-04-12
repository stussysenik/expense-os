;;;; category-test.lisp — Tests for the category tree operations
;;;;
;;;; Verifies find-category, walk-tree, subtree-ids, and category-path
;;;; against the seed category tree from data.lisp.

(defpackage #:expense-kernel/test/category
  (:use #:cl #:fiveam)
  (:import-from #:expense-kernel/category
                #:find-category
                #:walk-tree
                #:subtree-ids
                #:category-path
                #:category-node-id
                #:category-node-label
                #:category-node-children)
  (:import-from #:expense-kernel/data
                #:*category-tree*))

(in-package #:expense-kernel/test/category)

;;; Define the top-level test suite (first file loaded creates it)
(def-suite :expense-kernel
  :description "All expense-kernel tests")

;;; Register the test suite under the top-level :expense-kernel suite
(def-suite :expense-kernel/category :in :expense-kernel)
(in-suite :expense-kernel/category)

;;; --------------------------------------------------------------------------
;;; find-category
;;; --------------------------------------------------------------------------

(test find-category-root
  "Finding the root node by :ROOT should succeed."
  (let ((node (find-category *category-tree* :root)))
    (is (not (null node)))
    (is (eq :root (category-node-id node)))))

(test find-category-leaf
  "Finding a leaf node like :FOOD-GROCERIES should return the correct node."
  (let ((node (find-category *category-tree* :food-groceries)))
    (is (not (null node)))
    (is (eq :food-groceries (category-node-id node)))
    (is (string= "Groceries" (category-node-label node)))))

(test find-category-mid-level
  "Finding a mid-level node like :TRANSPORT should work."
  (let ((node (find-category *category-tree* :transport)))
    (is (not (null node)))
    (is (eq :transport (category-node-id node)))
    (is (string= "Transport" (category-node-label node)))))

(test find-category-not-found
  "Searching for a non-existent id returns NIL."
  (is (null (find-category *category-tree* :does-not-exist))))

;;; --------------------------------------------------------------------------
;;; walk-tree
;;; --------------------------------------------------------------------------

(test walk-tree-visits-all
  "walk-tree should visit every node in the tree (15 categories + root = 16)."
  (let ((count 0))
    (walk-tree *category-tree*
               (lambda (node)
                 (declare (ignore node))
                 (incf count)))
    ;; Root + 6 groups + 14 leaves = at least 16 nodes
    ;; (root, food-and-drink, groceries, restaurants, coffee, fast-food,
    ;;  transport, public-transit, fuel, rideshare,
    ;;  housing, rent, utilities,
    ;;  shopping, clothing, electronics,
    ;;  entertainment, streaming, events,
    ;;  uncategorized)
    (is (= 20 count))))

;;; --------------------------------------------------------------------------
;;; subtree-ids
;;; --------------------------------------------------------------------------

(test subtree-ids-food
  "subtree-ids on Food & Drink should return the parent + 4 children."
  (let* ((food (find-category *category-tree* :food-and-drink))
         (ids  (subtree-ids food)))
    (is (= 5 (length ids)))
    (is (member :food-and-drink ids))
    (is (member :food-groceries ids))
    (is (member :food-restaurants ids))
    (is (member :food-coffee ids))
    (is (member :food-fast-food ids))))

(test subtree-ids-leaf
  "subtree-ids on a leaf node returns just that node's id."
  (let* ((leaf (find-category *category-tree* :housing-rent))
         (ids  (subtree-ids leaf)))
    (is (= 1 (length ids)))
    (is (member :housing-rent ids))))

;;; --------------------------------------------------------------------------
;;; category-path
;;; --------------------------------------------------------------------------

(test category-path-deep
  "category-path to :FOOD-GROCERIES should return (:ROOT :FOOD-AND-DRINK :FOOD-GROCERIES)."
  (let ((path (category-path *category-tree* :food-groceries)))
    (is (not (null path)))
    (is (equal '(:root :food-and-drink :food-groceries) path))))

(test category-path-root
  "category-path to :ROOT returns (:ROOT)."
  (let ((path (category-path *category-tree* :root)))
    (is (equal '(:root) path))))

(test category-path-not-found
  "category-path for a non-existent id returns NIL."
  (is (null (category-path *category-tree* :nonexistent))))
