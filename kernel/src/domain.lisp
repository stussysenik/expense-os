;;;; domain.lisp — Domain ontology system for ExpenseOS
;;;;
;;;; Defines a hierarchical domain tree that organises the financial knowledge
;;;; space into structured regions: spending, debt, and health.  Each node in
;;;; the domain tree carries an optional ENTITY-TYPE that links the domain to
;;;; concrete entity sets (categories, merchants, patterns, accounts, etc.).
;;;;
;;;; Key operations:
;;;;   find-domain     — DFS lookup by keyword id
;;;;   domain-path     — ancestry path from root to a node
;;;;   domain-entities — collect all nodes with a given entity-type

(in-package #:expense-kernel/domain)

;;; --------------------------------------------------------------------------
;;; Struct
;;; --------------------------------------------------------------------------

(defstruct domain-node
  "A node in the hierarchical financial knowledge domain tree.
   ENTITY-TYPE, when non-NIL, links this domain to a concrete entity set
   (e.g., :category, :merchant, :pattern, :account, :schedule).
   ATTRIBUTES is an alist of arbitrary key-value metadata for the domain."
  (id nil :type keyword)
  (label "" :type string)
  (parent-id nil :type (or keyword null))
  (children nil :type list)
  (entity-type nil :type (or keyword null))
  (attributes nil :type list))

;;; --------------------------------------------------------------------------
;;; Default domain tree
;;; --------------------------------------------------------------------------
;;;
;;; :financial
;;;   :financial-spending
;;;     :spending-categories  (entity-type :category)
;;;     :spending-merchants   (entity-type :merchant)
;;;     :spending-patterns    (entity-type :pattern)
;;;   :financial-debt
;;;     :debt-accounts        (entity-type :account)
;;;     :debt-schedule        (entity-type :schedule)
;;;   :financial-health
;;;     :health-utilization
;;;     :health-velocity

(defparameter *domain-tree*
  (make-domain-node
   :id :financial
   :label "Financial"
   :parent-id nil
   :children
   (list
    ;; ── Spending ─────────────────────────────────────────────────
    (make-domain-node
     :id :financial-spending
     :label "Spending"
     :parent-id :financial
     :children
     (list
      (make-domain-node
       :id :spending-categories
       :label "Spending Categories"
       :parent-id :financial-spending
       :entity-type :category
       :attributes '((:description . "Hierarchical category taxonomy for expense classification")))
      (make-domain-node
       :id :spending-merchants
       :label "Spending Merchants"
       :parent-id :financial-spending
       :entity-type :merchant
       :attributes '((:description . "Known merchants and their category affiliations")))
      (make-domain-node
       :id :spending-patterns
       :label "Spending Patterns"
       :parent-id :financial-spending
       :entity-type :pattern
       :attributes '((:description . "Recurring behavioural patterns observed in spend data")))))

    ;; ── Debt ─────────────────────────────────────────────────────
    (make-domain-node
     :id :financial-debt
     :label "Debt"
     :parent-id :financial
     :children
     (list
      (make-domain-node
       :id :debt-accounts
       :label "Debt Accounts"
       :parent-id :financial-debt
       :entity-type :account
       :attributes '((:description . "Credit cards, loans, and other liability accounts")))
      (make-domain-node
       :id :debt-schedule
       :label "Debt Schedule"
       :parent-id :financial-debt
       :entity-type :schedule
       :attributes '((:description . "Repayment schedules and upcoming due dates")))))

    ;; ── Health ────────────────────────────────────────────────────
    (make-domain-node
     :id :financial-health
     :label "Financial Health"
     :parent-id :financial
     :children
     (list
      (make-domain-node
       :id :health-utilization
       :label "Utilization"
       :parent-id :financial-health
       :entity-type nil
       :attributes '((:description . "Credit utilization and budget burn-rate metrics")))
      (make-domain-node
       :id :health-velocity
       :label "Velocity"
       :parent-id :financial-health
       :entity-type nil
       :attributes '((:description . "Spend velocity trends over time")))))))
  "The default financial knowledge domain ontology tree.")

;;; --------------------------------------------------------------------------
;;; Traversal helpers
;;; --------------------------------------------------------------------------

(defun find-domain (tree id)
  "Depth-first search for a domain-node whose ID matches ID.
   TREE is the root domain-node.  Returns the matching node or NIL."
  (when (null tree)
    (return-from find-domain nil))
  (when (eq (domain-node-id tree) id)
    (return-from find-domain tree))
  (dolist (child (domain-node-children tree))
    (let ((result (find-domain child id)))
      (when result
        (return-from find-domain result)))))

(defun domain-path (tree id)
  "Return the ancestry path from the root to the node with ID as a list of
   keyword ids, e.g. (:financial :financial-spending :spending-categories).
   Returns NIL if ID is not found in TREE."
  (labels ((search-path (node path)
             (let ((new-path (append path (list (domain-node-id node)))))
               (when (eq (domain-node-id node) id)
                 (return-from domain-path new-path))
               (dolist (child (domain-node-children node))
                 (search-path child new-path)))))
    (search-path tree '())
    nil))

(defun domain-entities (tree entity-type)
  "Collect all domain-node structs in TREE whose ENTITY-TYPE matches ENTITY-TYPE.
   Returns a list of matching domain-node structs."
  (let ((result '()))
    (labels ((walk (node)
               (when (eq (domain-node-entity-type node) entity-type)
                 (push node result))
               (dolist (child (domain-node-children node))
                 (walk child))))
      (walk tree))
    (nreverse result)))
