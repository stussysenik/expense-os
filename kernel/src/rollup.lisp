;;;; rollup.lisp — Spend aggregation and velocity trend detection
;;;;
;;;; Given a list of classified transactions and a date range, compute-rollup
;;;; produces a spend-rollup struct containing:
;;;;   - total spent in the period
;;;;   - daily average (total / days)
;;;;   - velocity trend (:increasing, :stable, :decreasing)
;;;;   - category breakdown sorted by subtotal descending
;;;;   - top merchants sorted by total descending
;;;;   - transaction count

(in-package #:expense-kernel/rollup)

;;; --------------------------------------------------------------------------
;;; Struct
;;; --------------------------------------------------------------------------

(defstruct spend-rollup
  "Aggregated spending summary for a date range."
  (currency-code "CZK" :type string)
  (total-spent 0 :type number)
  (period-start "" :type string)
  (period-end "" :type string)
  (daily-average 0 :type number)
  (velocity-trend :stable :type keyword)
  (category-breakdown nil :type list)
  (top-merchants nil :type list)
  (transaction-count 0 :type integer))

;;; --------------------------------------------------------------------------
;;; Date helpers
;;; --------------------------------------------------------------------------

(defun parse-date-string (date-str)
  "Parse an ISO date string YYYY-MM-DD into (year month day) list.
   Returns a list of three integers."
  (let ((year  (parse-integer (subseq date-str 0 4)))
        (month (parse-integer (subseq date-str 5 7)))
        (day   (parse-integer (subseq date-str 8 10))))
    (list year month day)))

(defun date-to-universal (date-str)
  "Convert YYYY-MM-DD string to universal time."
  (destructuring-bind (year month day) (parse-date-string date-str)
    (encode-universal-time 0 0 0 day month year 0)))

(defun days-in-period (period-start period-end)
  "Compute the number of days between two YYYY-MM-DD strings (inclusive)."
  (let ((start (date-to-universal period-start))
        (end   (date-to-universal period-end)))
    (max 1 (1+ (floor (- end start) 86400)))))

(defun timestamp-to-date (timestamp)
  "Extract YYYY-MM-DD from an ISO 8601 timestamp string.
   Handles both 2026-04-01 and 2026-04-01T10:30:00Z formats."
  (if (>= (length timestamp) 10)
      (subseq timestamp 0 10)
      timestamp))

(defun date-in-first-half-p (date-str period-start period-end)
  "Return T if DATE-STR falls in the first half of the period."
  (let ((d (date-to-universal date-str))
        (s (date-to-universal period-start))
        (e (date-to-universal period-end)))
    (let ((midpoint (+ s (floor (- e s) 2))))
      (<= d midpoint))))

;;; --------------------------------------------------------------------------
;;; Aggregation
;;; --------------------------------------------------------------------------

(defun compute-rollup (transactions period-start period-end)
  "Compute a spend-rollup from a list of classified transaction alists.
   Each transaction should have :AMOUNT (integer), :CATEGORY-ID (keyword),
   :MERCHANT-NAME (string or nil), and :TIMESTAMP (ISO 8601 string).
   PERIOD-START and PERIOD-END are YYYY-MM-DD strings."
  (let ((total 0)
        (count (length transactions))
        (category-totals (make-hash-table :test 'eq))    ; keyword → subtotal
        (category-counts (make-hash-table :test 'eq))    ; keyword → count
        (category-labels (make-hash-table :test 'eq))    ; keyword → label
        (merchant-totals (make-hash-table :test 'equal)) ; string  → subtotal
        (first-half-total 0)
        (second-half-total 0)
        (currency-code "CZK"))

    ;; Single pass over transactions
    (dolist (txn transactions)
      (let* ((amount      (or (cdr (assoc :amount txn)) 0))
             (cat-id      (or (cdr (assoc :category-id txn)) :uncategorized))
             (cat-label   (or (cdr (assoc :category-label txn)) "Uncategorized"))
             (merchant    (cdr (assoc :merchant-name txn)))
             (timestamp   (or (cdr (assoc :timestamp txn)) period-start))
             (date        (timestamp-to-date timestamp))
             (cur         (cdr (assoc :currency-code txn))))

        ;; Use currency from first transaction that has one
        (when (and cur (string/= cur ""))
          (setf currency-code cur))

        (incf total amount)

        ;; Category breakdown
        (incf (gethash cat-id category-totals 0) amount)
        (incf (gethash cat-id category-counts 0) 1)
        (setf (gethash cat-id category-labels) cat-label)

        ;; Merchant breakdown
        (when (and merchant (stringp merchant) (string/= merchant ""))
          (incf (gethash merchant merchant-totals 0) amount))

        ;; Velocity: first half vs second half
        (if (date-in-first-half-p date period-start period-end)
            (incf first-half-total amount)
            (incf second-half-total amount))))

    ;; Compute daily average
    (let* ((days (days-in-period period-start period-end))
           (daily-avg (if (> days 0) (round total days) 0)))

      ;; Compute velocity trend
      (let ((velocity (cond
                        ((zerop first-half-total) :stable)
                        ((> second-half-total (* first-half-total 1.15)) :increasing)
                        ((< second-half-total (* first-half-total 0.85)) :decreasing)
                        (t :stable))))

        ;; Build category breakdown: list of alists sorted by total desc
        (let ((cat-breakdown '()))
          (maphash (lambda (cat-id subtotal)
                     (push (list (cons :id cat-id)
                                 (cons :label (gethash cat-id category-labels "Unknown"))
                                 (cons :total subtotal)
                                 (cons :transaction-count (gethash cat-id category-counts 0))
                                 (cons :percentage (if (> total 0)
                                                       (float (* 100 (/ subtotal total)))
                                                       0.0)))
                           cat-breakdown))
                   category-totals)
          (setf cat-breakdown
                (sort cat-breakdown #'> :key (lambda (entry) (cdr (assoc :total entry)))))

          ;; Build top merchants: list of alists sorted by total desc
          (let ((top-merchants '()))
            (maphash (lambda (name subtotal)
                       (push (list (cons :name name)
                                   (cons :total subtotal))
                             top-merchants))
                     merchant-totals)
            (setf top-merchants
                  (sort top-merchants #'> :key (lambda (entry) (cdr (assoc :total entry)))))

            ;; Assemble the rollup struct
            (make-spend-rollup
             :currency-code currency-code
             :total-spent total
             :period-start period-start
             :period-end period-end
             :daily-average daily-avg
             :velocity-trend velocity
             :category-breakdown cat-breakdown
             :top-merchants top-merchants
             :transaction-count count)))))))
