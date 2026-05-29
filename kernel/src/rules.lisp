;;;; rules.lisp — Rule engine for spending insights
;;;;
;;;; A spending-rule is a predicate over a context alist that fires when the
;;;; predicate returns true, producing an insight message derived from the
;;;; rule's insight-template.
;;;;
;;;; The context alist expected by rules:
;;;;   :category-breakdown — alist of (category-id . total-amount)
;;;;   :velocity-trend     — keyword: :increasing | :stable | :decreasing
;;;;   :total-spent        — total numeric amount for the period
;;;;
;;;; Key operations:
;;;;   evaluate-rules  — evaluate a list of rules against a context alist,
;;;;                     returning fired rule results

(in-package #:expense-kernel/rules)

;;; --------------------------------------------------------------------------
;;; Struct
;;; --------------------------------------------------------------------------

(defstruct spending-rule
  "A single declarative spending insight rule.
   PREDICATE is a function of one argument (the context alist) that returns
   true when the rule fires.
   INSIGHT-TEMPLATE is a format-style string that may reference derived values;
   the formatted message is produced by evaluate-rules."
  (id nil :type keyword)
  (label "" :type string)
  (description "" :type string)
  (predicate nil)                ; function: context-alist → boolean
  (severity :info :type keyword) ; :info | :warning | :alert
  (insight-template "" :type string))

;;; --------------------------------------------------------------------------
;;; Context helpers
;;; --------------------------------------------------------------------------

(defun category-total (context category-id)
  "Return the total spend for CATEGORY-ID from the context :category-breakdown.
   The breakdown is an alist of (category-id . total).  Returns 0 if absent."
  (let ((breakdown (cdr (assoc :category-breakdown context))))
    (or (cdr (assoc category-id breakdown)) 0)))

(defun total-food-spend (context)
  "Return the combined total for all food-related categories in CONTEXT."
  (+ (category-total context :food-fast-food)
     (category-total context :food-restaurants)
     (category-total context :food-coffee)
     (category-total context :food-groceries)))

(defun total-spend (context)
  "Return the total spend from CONTEXT, or sum of category breakdown if absent."
  (or (cdr (assoc :total-spent context))
      (let ((breakdown (cdr (assoc :category-breakdown context))))
        (reduce #'+ breakdown :key #'cdr :initial-value 0))))

(defun dominant-category-percentage (context)
  "Return the highest single-category percentage of total spend in CONTEXT.
   Returns 0 when total is zero."
  (let ((total (total-spend context))
        (breakdown (cdr (assoc :category-breakdown context))))
    (if (or (zerop total) (null breakdown))
        0
        (reduce #'max breakdown
                :key (lambda (entry) (/ (cdr entry) total))
                :initial-value 0))))

;;; --------------------------------------------------------------------------
;;; Predefined rules
;;; --------------------------------------------------------------------------

(defparameter *default-rules*
  (list

   ;; 1. Restaurant spend is more than 2× grocery spend
   (make-spending-rule
    :id :high-restaurant-low-grocery
    :label "High Restaurant vs Grocery Ratio"
    :description "Spending on restaurants is more than twice the grocery spend, suggesting dining out frequently."
    :severity :warning
    :predicate (lambda (context)
                 (let ((restaurant (category-total context :food-restaurants))
                       (grocery    (category-total context :food-groceries)))
                   (and (> grocery 0)
                        (> restaurant (* 2 grocery)))))
    :insight-template "Restaurant spending is over 2× your grocery spend — consider cooking at home more often.")

   ;; 2. Velocity trend is :increasing
   (make-spending-rule
    :id :increasing-velocity
    :label "Increasing Spend Velocity"
    :description "Spending is accelerating — the second half of the period shows significantly higher spend than the first."
    :severity :info
    :predicate (lambda (context)
                 (eq (cdr (assoc :velocity-trend context)) :increasing))
    :insight-template "Your spending velocity is increasing — you are on track to exceed last period.")

   ;; 3. Single category dominates (> 40% of total)
   (make-spending-rule
    :id :single-category-dominance
    :label "Single Category Dominance"
    :description "One spending category accounts for more than 40% of total spend."
    :severity :warning
    :predicate (lambda (context)
                 (> (dominant-category-percentage context) 0.40))
    :insight-template "A single category accounts for over 40% of your spending — consider whether this is intentional.")

   ;; 4. Fast food > 15% of food spend
   (make-spending-rule
    :id :high-fast-food-ratio
    :label "High Fast Food Ratio"
    :description "Fast food represents more than 15% of total food spend."
    :severity :info
    :predicate (lambda (context)
                 (let ((fast-food (category-total context :food-fast-food))
                       (food-total (total-food-spend context)))
                   (and (> food-total 0)
                        (> fast-food (* 0.15 food-total)))))
    :insight-template "Fast food accounts for more than 15% of your food budget — look for cheaper meal alternatives.")

   ;; 5. Streaming services are accumulating
   (make-spending-rule
    :id :streaming-accumulation
    :label "Streaming Service Accumulation"
    :description "Streaming subscription spend is notable — you may be paying for services you rarely use."
    :severity :info
    :predicate (lambda (context)
                 (let ((streaming (category-total context :entertainment-streaming))
                       (total     (total-spend context)))
                   (and (> total 0)
                        (> streaming (* 0.05 total)))))
    :insight-template "Streaming services account for over 5% of total spend — review active subscriptions for unused services."))

  "The default set of spending insight rules evaluated by EVALUATE-RULES.")

;;; --------------------------------------------------------------------------
;;; Evaluation
;;; --------------------------------------------------------------------------

(defun evaluate-rules (rules context)
  "Evaluate each rule in RULES against the CONTEXT alist.
   Returns a list of fired-rule alists, each with:
     :rule-id   — keyword id of the fired rule
     :label     — human-readable rule label
     :severity  — :info, :warning, or :alert
     :message   — formatted insight message string"
  (let ((fired '()))
    (dolist (rule rules)
      (handler-case
          (when (funcall (spending-rule-predicate rule) context)
            (push (list (cons :rule-id  (spending-rule-id rule))
                        (cons :label    (spending-rule-label rule))
                        (cons :severity (spending-rule-severity rule))
                        (cons :message  (spending-rule-insight-template rule)))
                  fired))
        (error (e)
          ;; Swallow predicate errors so one bad rule does not block others
          (format t "~&[rules] Rule ~A predicate error: ~A~%"
                  (spending-rule-id rule) e))))
    (nreverse fired)))
