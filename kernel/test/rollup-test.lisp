;;;; rollup-test.lisp — Tests for spend rollup computation
;;;;
;;;; Verifies that compute-rollup correctly:
;;;;   - Sums amounts to get total-spent
;;;;   - Computes daily average (total / days in period)
;;;;   - Detects velocity trends (increasing / decreasing / stable)
;;;;   - Builds category breakdown sorted by subtotal
;;;;   - Counts transactions

(defpackage #:expense-kernel/test/rollup
  (:use #:cl #:fiveam)
  (:import-from #:expense-kernel/rollup
                #:compute-rollup
                #:spend-rollup-total-spent
                #:spend-rollup-daily-average
                #:spend-rollup-velocity-trend
                #:spend-rollup-category-breakdown
                #:spend-rollup-top-merchants
                #:spend-rollup-transaction-count
                #:spend-rollup-currency-code))

(in-package #:expense-kernel/test/rollup)

(def-suite :expense-kernel/rollup :in :expense-kernel)
(in-suite :expense-kernel/rollup)

;;; --------------------------------------------------------------------------
;;; Helper to build classified transaction alists
;;; --------------------------------------------------------------------------

(defun make-classified-txn (amount category-id category-label timestamp
                            &key (merchant-name nil) (currency "CZK"))
  "Build a classified transaction alist for rollup testing."
  (let ((txn (list (cons :amount amount)
                   (cons :category-id category-id)
                   (cons :category-label category-label)
                   (cons :timestamp timestamp)
                   (cons :currency-code currency))))
    (when merchant-name
      (push (cons :merchant-name merchant-name) txn))
    txn))

;;; --------------------------------------------------------------------------
;;; Basic rollup
;;; --------------------------------------------------------------------------

(test rollup-total-spent
  "Total spent should be the sum of all transaction amounts."
  (let* ((txns (list
                (make-classified-txn 1000 :food-groceries "Groceries" "2026-03-05T10:00:00Z"
                                     :merchant-name "Albert")
                (make-classified-txn 500  :food-groceries "Groceries" "2026-03-10T12:00:00Z"
                                     :merchant-name "Billa")
                (make-classified-txn 200  :food-coffee "Coffee" "2026-03-15T08:00:00Z"
                                     :merchant-name "Starbucks")
                (make-classified-txn 1500 :transport-fuel "Fuel" "2026-03-20T14:00:00Z"
                                     :merchant-name "Shell")
                (make-classified-txn 300  :food-restaurants "Restaurants" "2026-03-25T19:00:00Z")))
         (rollup (compute-rollup txns "2026-03-01" "2026-03-31")))
    (is (= 3500 (spend-rollup-total-spent rollup)))))

(test rollup-transaction-count
  "Transaction count should match the number of input transactions."
  (let* ((txns (list
                (make-classified-txn 100 :food-groceries "Groceries" "2026-03-05T10:00:00Z")
                (make-classified-txn 200 :food-groceries "Groceries" "2026-03-10T10:00:00Z")
                (make-classified-txn 300 :transport-fuel "Fuel" "2026-03-15T10:00:00Z")))
         (rollup (compute-rollup txns "2026-03-01" "2026-03-31")))
    (is (= 3 (spend-rollup-transaction-count rollup)))))

(test rollup-daily-average
  "Daily average should be total / days in period (rounded)."
  ;; Period: March 1-31 = 31 days, total = 3100 → avg = 100
  (let* ((txns (list
                (make-classified-txn 1550 :food-groceries "Groceries" "2026-03-10T10:00:00Z")
                (make-classified-txn 1550 :food-groceries "Groceries" "2026-03-20T10:00:00Z")))
         (rollup (compute-rollup txns "2026-03-01" "2026-03-31")))
    (is (= 100 (spend-rollup-daily-average rollup)))))

(test rollup-currency-code
  "Currency code should come from transactions."
  (let* ((txns (list
                (make-classified-txn 100 :food-groceries "Groceries" "2026-03-05T10:00:00Z"
                                     :currency "EUR")))
         (rollup (compute-rollup txns "2026-03-01" "2026-03-31")))
    (is (string= "EUR" (spend-rollup-currency-code rollup)))))

;;; --------------------------------------------------------------------------
;;; Velocity trend detection
;;; --------------------------------------------------------------------------

(test rollup-velocity-stable
  "Equal spending in both halves should result in :STABLE velocity."
  ;; First half (March 1-15): 1000, Second half (March 16-31): 1000
  (let* ((txns (list
                (make-classified-txn 1000 :food-groceries "Groceries" "2026-03-10T10:00:00Z")
                (make-classified-txn 1000 :food-groceries "Groceries" "2026-03-25T10:00:00Z")))
         (rollup (compute-rollup txns "2026-03-01" "2026-03-31")))
    (is (eq :stable (spend-rollup-velocity-trend rollup)))))

(test rollup-velocity-increasing
  "Much higher spending in second half should result in :INCREASING velocity."
  ;; First half: 100, Second half: 900 (900 > 100 * 1.15)
  (let* ((txns (list
                (make-classified-txn 100 :food-groceries "Groceries" "2026-03-05T10:00:00Z")
                (make-classified-txn 900 :food-groceries "Groceries" "2026-03-25T10:00:00Z")))
         (rollup (compute-rollup txns "2026-03-01" "2026-03-31")))
    (is (eq :increasing (spend-rollup-velocity-trend rollup)))))

(test rollup-velocity-decreasing
  "Much lower spending in second half should result in :DECREASING velocity."
  ;; First half: 900, Second half: 100 (100 < 900 * 0.85 = 765)
  (let* ((txns (list
                (make-classified-txn 900 :food-groceries "Groceries" "2026-03-05T10:00:00Z")
                (make-classified-txn 100 :food-groceries "Groceries" "2026-03-25T10:00:00Z")))
         (rollup (compute-rollup txns "2026-03-01" "2026-03-31")))
    (is (eq :decreasing (spend-rollup-velocity-trend rollup)))))

;;; --------------------------------------------------------------------------
;;; Category breakdown
;;; --------------------------------------------------------------------------

(test rollup-category-breakdown
  "Category breakdown should group by category and sort by total descending."
  (let* ((txns (list
                (make-classified-txn 500  :food-groceries "Groceries" "2026-03-05T10:00:00Z")
                (make-classified-txn 300  :food-groceries "Groceries" "2026-03-10T10:00:00Z")
                (make-classified-txn 200  :transport-fuel "Fuel" "2026-03-15T10:00:00Z")
                (make-classified-txn 1000 :housing-rent "Rent" "2026-03-01T10:00:00Z")))
         (rollup (compute-rollup txns "2026-03-01" "2026-03-31"))
         (breakdown (spend-rollup-category-breakdown rollup)))
    ;; 3 categories
    (is (= 3 (length breakdown)))
    ;; First should be rent (1000), then groceries (800), then fuel (200)
    (is (eq :housing-rent (cdr (assoc :id (first breakdown)))))
    (is (= 1000 (cdr (assoc :total (first breakdown)))))
    (is (eq :food-groceries (cdr (assoc :id (second breakdown)))))
    (is (= 800 (cdr (assoc :total (second breakdown)))))
    (is (eq :transport-fuel (cdr (assoc :id (third breakdown)))))
    (is (= 200 (cdr (assoc :total (third breakdown)))))))

;;; --------------------------------------------------------------------------
;;; Top merchants
;;; --------------------------------------------------------------------------

(test rollup-top-merchants
  "Top merchants should group by merchant name and sort by total descending."
  (let* ((txns (list
                (make-classified-txn 500 :food-groceries "Groceries" "2026-03-05T10:00:00Z"
                                     :merchant-name "Albert")
                (make-classified-txn 300 :food-groceries "Groceries" "2026-03-10T10:00:00Z"
                                     :merchant-name "Albert")
                (make-classified-txn 200 :food-groceries "Groceries" "2026-03-15T10:00:00Z"
                                     :merchant-name "Billa")))
         (rollup (compute-rollup txns "2026-03-01" "2026-03-31"))
         (merchants (spend-rollup-top-merchants rollup)))
    (is (= 2 (length merchants)))
    ;; Albert total = 800, Billa total = 200
    (is (string= "Albert" (cdr (assoc :name (first merchants)))))
    (is (= 800 (cdr (assoc :total (first merchants)))))
    (is (string= "Billa" (cdr (assoc :name (second merchants)))))
    (is (= 200 (cdr (assoc :total (second merchants)))))))

;;; --------------------------------------------------------------------------
;;; Ten-transaction comprehensive test
;;; --------------------------------------------------------------------------

(test rollup-ten-transactions
  "Comprehensive test with 10 transactions checking all rollup fields."
  (let* ((txns (list
                (make-classified-txn 1200 :food-groceries "Groceries" "2026-03-02T10:00:00Z"
                                     :merchant-name "Albert")
                (make-classified-txn 800  :food-groceries "Groceries" "2026-03-05T10:00:00Z"
                                     :merchant-name "Billa")
                (make-classified-txn 350  :food-restaurants "Restaurants" "2026-03-07T19:00:00Z")
                (make-classified-txn 150  :food-coffee "Coffee" "2026-03-08T08:00:00Z"
                                     :merchant-name "Starbucks")
                (make-classified-txn 2500 :transport-fuel "Fuel" "2026-03-12T14:00:00Z"
                                     :merchant-name "Shell")
                (make-classified-txn 450  :food-groceries "Groceries" "2026-03-18T10:00:00Z"
                                     :merchant-name "Lidl")
                (make-classified-txn 200  :entertainment-streaming "Streaming" "2026-03-20T10:00:00Z"
                                     :merchant-name "Netflix")
                (make-classified-txn 180  :transport-public-transit "Public Transit" "2026-03-22T07:00:00Z"
                                     :merchant-name "DPP")
                (make-classified-txn 600  :shopping-clothing "Clothing" "2026-03-25T15:00:00Z"
                                     :merchant-name "Zara")
                (make-classified-txn 900  :food-groceries "Groceries" "2026-03-28T11:00:00Z"
                                     :merchant-name "Albert")))
         (rollup (compute-rollup txns "2026-03-01" "2026-03-31")))
    ;; Total: 1200+800+350+150+2500+450+200+180+600+900 = 7330
    (is (= 7330 (spend-rollup-total-spent rollup)))
    (is (= 10 (spend-rollup-transaction-count rollup)))
    ;; Daily avg: 7330 / 31 = ~236 (rounded)
    (is (= (round 7330 31) (spend-rollup-daily-average rollup)))
    ;; Verify currency
    (is (string= "CZK" (spend-rollup-currency-code rollup)))))
