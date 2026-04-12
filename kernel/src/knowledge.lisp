;;;; knowledge.lisp — Knowledge graph builder for ExpenseOS
;;;;
;;;; Bridges the domain ontology, category tree, and merchant registry into a
;;;; single expense-graph so that relational queries can traverse across all
;;;; three entity spaces.
;;;;
;;;; Graph node id conventions:
;;;;   Category  nodes  — keyword category-id (e.g., :food-groceries)
;;;;   Merchant  nodes  — keyword merchant-id  (e.g., :merchant-albert)
;;;;   Domain    nodes  — keyword domain-id    (e.g., :spending-categories)
;;;;
;;;; Graph edge labels (strings):
;;;;   "categorized-as"  — merchant → category
;;;;   "child-of"        — category → parent-category
;;;;   "domain-contains" — domain-node → entity set id
;;;;
;;;; Key operations:
;;;;   build-knowledge-graph  — construct the full knowledge graph
;;;;   enrich-graph           — attach spending amounts as edge weights
;;;;   query-related          — BFS up to N hops, return related entities

(in-package #:expense-kernel/knowledge)

;;; --------------------------------------------------------------------------
;;; Internal: populate category subgraph
;;; --------------------------------------------------------------------------

(defun add-category-nodes (graph category-tree)
  "Walk CATEGORY-TREE and add each category as a node in GRAPH.
   Also adds a 'child-of' edge from each non-root category to its parent."
  (walk-tree category-tree
             (lambda (node)
               (let ((id        (category-node-id node))
                     (parent-id (category-node-parent-id node)))
                 (add-node graph id
                           (list (cons :type  :category)
                                 (cons :label (category-node-label node))
                                 (cons :id    id)))
                 (when parent-id
                   (add-edge graph id parent-id "child-of"))))))

;;; --------------------------------------------------------------------------
;;; Internal: populate merchant subgraph
;;; --------------------------------------------------------------------------

(defun add-merchant-nodes (graph merchants)
  "Add each merchant in MERCHANTS as a node in GRAPH.
   Also adds a 'categorized-as' edge from each merchant to its category."
  (dolist (m merchants)
    (let ((id  (merchant-node-id m))
          (cat (merchant-node-category-id m)))
      (add-node graph id
                (list (cons :type  :merchant)
                      (cons :label (merchant-node-name m))
                      (cons :id    id)
                      (cons :category-id cat)))
      (add-edge graph id cat "categorized-as"))))

;;; --------------------------------------------------------------------------
;;; Internal: populate domain subgraph
;;; --------------------------------------------------------------------------

(defun add-domain-nodes (graph domain-tree)
  "Walk DOMAIN-TREE and add each domain-node to GRAPH.
   Adds 'domain-contains' edges from domain nodes with an entity-type to the
   entity-type root node (a virtual node named after the entity-type keyword)."
  (labels ((walk (node)
             (let ((id          (domain-node-id node))
                   (entity-type (domain-node-entity-type node)))
               (add-node graph id
                         (list (cons :type        :domain)
                               (cons :label       (domain-node-label node))
                               (cons :id          id)
                               (cons :entity-type entity-type)))
               (when entity-type
                 ;; Link domain node to the virtual entity-type bucket node
                 (add-edge graph id entity-type "domain-contains"))
               (dolist (child (domain-node-children node))
                 (walk child)))))
    (walk domain-tree)))

;;; --------------------------------------------------------------------------
;;; Public: build-knowledge-graph
;;; --------------------------------------------------------------------------

(defun build-knowledge-graph (category-tree merchants)
  "Build and return an expense-graph populated with:
     - Category nodes from CATEGORY-TREE with 'child-of' edges
     - Merchant nodes from MERCHANTS with 'categorized-as' edges
     - Domain nodes from *DOMAIN-TREE* with 'domain-contains' edges"
  (let ((graph (make-expense-graph)))
    (add-category-nodes graph category-tree)
    (add-merchant-nodes graph merchants)
    (add-domain-nodes   graph *domain-tree*)
    graph))

;;; --------------------------------------------------------------------------
;;; Public: enrich-graph
;;; --------------------------------------------------------------------------

(defun enrich-graph (graph rollup-category-breakdown)
  "Enrich GRAPH with spending amounts from ROLLUP-CATEGORY-BREAKDOWN.
   ROLLUP-CATEGORY-BREAKDOWN is the :category-breakdown list from a spend-rollup:
     a list of alists each with :id (keyword), :total (number), :percentage (float).
   Adds a 'spending-amount' edge from each category node to a virtual
   :spend-summary node that holds the aggregated total."
  (add-node graph :spend-summary
            (list (cons :type  :summary)
                  (cons :label "Spend Summary")
                  (cons :id    :spend-summary)))
  (dolist (entry rollup-category-breakdown)
    (let ((cat-id  (cdr (assoc :id entry)))
          (total   (cdr (assoc :total entry))))
      (when (and cat-id total)
        (add-edge graph cat-id :spend-summary
                  (list (cons :label "spending-amount")
                        (cons :amount total))))))
  graph)

;;; --------------------------------------------------------------------------
;;; Public: query-related
;;; --------------------------------------------------------------------------

(defun query-related (graph start-id &key (max-hops 2))
  "BFS from START-ID for up to MAX-HOPS hops, returning related entities.
   Each result is an alist with:
     :id         — node id
     :data       — node data alist
     :edge-label — label of the edge from the previous node (string or alist)
     :hops       — number of hops from start-id"
  (let ((visited (make-hash-table :test 'equal))
        ;; Queue entries: (node-id hops edge-label)
        (queue   (list (list start-id 0 nil)))
        (result  '()))
    (setf (gethash start-id visited) t)
    (loop while queue do
      (destructuring-bind (current hops edge-label) (pop queue)
        (let ((data (node-data graph current)))
          (when (> hops 0)
            ;; Only collect non-origin nodes
            (push (list (cons :id         current)
                        (cons :data       data)
                        (cons :edge-label edge-label)
                        (cons :hops       hops))
                  result)))
        (when (< hops max-hops)
          (dolist (edge (neighbors graph current))
            (let ((neighbor    (car edge))
                  (edge-lbl    (cdr edge)))
              (unless (gethash neighbor visited)
                (setf (gethash neighbor visited) t)
                (setf queue (append queue
                                    (list (list neighbor (1+ hops) edge-lbl))))))))))
    (nreverse result)))
