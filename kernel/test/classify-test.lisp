;;;; classify-test.lisp — Tests for the transaction classification pipeline
;;;;
;;;; Verifies that classify-transaction correctly routes:
;;;;   - Known merchant descriptions → merchant's category
;;;;   - Category-pattern descriptions → matching category
;;;;   - Unknown descriptions → :uncategorized

(defpackage #:expense-kernel/test/classify
  (:use #:cl #:fiveam)
  (:import-from #:expense-kernel/classify
                #:classify-transaction
                #:classify-batch)
  (:import-from #:expense-kernel/data
                #:*category-tree*
                #:*merchant-patterns*))

(in-package #:expense-kernel/test/classify)

(def-suite :expense-kernel/classify :in :expense-kernel)
(in-suite :expense-kernel/classify)

;;; --------------------------------------------------------------------------
;;; Helper to build a minimal transaction alist
;;; --------------------------------------------------------------------------

(defun make-txn (id description &key (amount 100) (currency "CZK"))
  "Build a minimal transaction alist for testing."
  (list (cons :id id)
        (cons :description description)
        (cons :amount amount)
        (cons :currency-code currency)
        (cons :timestamp "2026-04-01T10:00:00Z")))

;;; --------------------------------------------------------------------------
;;; Single transaction classification
;;; --------------------------------------------------------------------------

(test classify-merchant-albert
  "Albert supermarket should be classified as :FOOD-GROCERIES via merchant match."
  (let* ((txn (make-txn "1" "Albert supermarket Praha"))
         (result (classify-transaction txn *category-tree* *merchant-patterns*)))
    (is (eq :food-groceries (cdr (assoc :category-id result))))
    (is (string= "Groceries" (cdr (assoc :category-label result))))
    (is (string= "Albert" (cdr (assoc :merchant-name result))))))

(test classify-merchant-dpp
  "DPP metro should be classified as :TRANSPORT-PUBLIC-TRANSIT."
  (let* ((txn (make-txn "2" "DPP metro jizdenka"))
         (result (classify-transaction txn *category-tree* *merchant-patterns*)))
    (is (eq :transport-public-transit (cdr (assoc :category-id result))))
    (is (string= "Public Transit" (cdr (assoc :category-label result))))))

(test classify-merchant-netflix
  "Netflix subscription should be classified as :ENTERTAINMENT-STREAMING."
  (let* ((txn (make-txn "3" "NETFLIX.COM monthly subscription"))
         (result (classify-transaction txn *category-tree* *merchant-patterns*)))
    (is (eq :entertainment-streaming (cdr (assoc :category-id result))))
    (is (string= "Streaming" (cdr (assoc :category-label result))))))

(test classify-pattern-pizzeria
  "A pizzeria description should match the restaurant category pattern."
  (let* ((txn (make-txn "4" "Pizzeria da Marco"))
         (result (classify-transaction txn *category-tree* *merchant-patterns*)))
    (is (eq :food-restaurants (cdr (assoc :category-id result))))
    (is (string= "Restaurants" (cdr (assoc :category-label result))))))

(test classify-pattern-kavarna
  "A kavarna (Czech for cafe) should match the coffee category pattern."
  (let* ((txn (make-txn "5" "Kavarna Slavia Praha"))
         (result (classify-transaction txn *category-tree* *merchant-patterns*)))
    (is (eq :food-coffee (cdr (assoc :category-id result))))
    (is (string= "Coffee" (cdr (assoc :category-label result))))))

(test classify-unknown
  "An unrecognizable description should fall back to :UNCATEGORIZED."
  (let* ((txn (make-txn "6" "SOME RANDOM VENDOR XYZ123"))
         (result (classify-transaction txn *category-tree* *merchant-patterns*)))
    (is (eq :uncategorized (cdr (assoc :category-id result))))
    (is (string= "Uncategorized" (cdr (assoc :category-label result))))))

;;; --------------------------------------------------------------------------
;;; Batch classification
;;; --------------------------------------------------------------------------

(test classify-batch-all
  "classify-batch should process multiple transactions correctly."
  (let* ((txns (list (make-txn "a" "Albert nakup")
                     (make-txn "b" "Uber ride")
                     (make-txn "c" "Unknown vendor")))
         (results (classify-batch txns *category-tree* *merchant-patterns*)))
    (is (= 3 (length results)))
    ;; Albert → groceries
    (is (eq :food-groceries
            (cdr (assoc :category-id (first results)))))
    ;; Uber → rideshare
    (is (eq :transport-rideshare
            (cdr (assoc :category-id (second results)))))
    ;; Unknown → uncategorized
    (is (eq :uncategorized
            (cdr (assoc :category-id (third results)))))))
