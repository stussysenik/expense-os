;;;; packages.lisp — Package definitions for the ExpenseOS domain kernel
;;;;
;;;; The kernel is split into focused packages, each owning a single concern:
;;;;   category  — hierarchical category tree (nodes, traversal, path lookup)
;;;;   merchant  — merchant pattern matching (alias-based substring search)
;;;;   classify  — transaction classification pipeline (merchant → pattern → fallback)
;;;;   rollup    — spend aggregation (totals, daily averages, velocity trends)
;;;;   graph     — generic adjacency-list graph (BFS, DFS) for entity relationships
;;;;   domain    — domain ontology tree (financial knowledge domains)
;;;;   rules     — rule engine for spending insights
;;;;   knowledge — knowledge graph builder bridging domains, categories, merchants
;;;;   data      — seed data (category tree + merchant patterns loaded at startup)
;;;;   api       — Hunchentoot HTTP server exposing JSON endpoints

(defpackage #:expense-kernel/category
  (:use #:cl)
  (:export #:category-node
           #:make-category-node
           #:category-node-id
           #:category-node-label
           #:category-node-parent-id
           #:category-node-children
           #:category-node-patterns
           #:find-category
           #:walk-tree
           #:subtree-ids
           #:category-path))

(defpackage #:expense-kernel/merchant
  (:use #:cl)
  (:export #:merchant-node
           #:make-merchant-node
           #:merchant-node-id
           #:merchant-node-name
           #:merchant-node-category-id
           #:merchant-node-aliases
           #:resolve-merchant))

(defpackage #:expense-kernel/classify
  (:use #:cl)
  (:import-from #:expense-kernel/category
                #:category-node
                #:category-node-id
                #:category-node-label
                #:category-node-patterns
                #:category-node-children
                #:find-category
                #:walk-tree)
  (:import-from #:expense-kernel/merchant
                #:merchant-node
                #:merchant-node-category-id
                #:merchant-node-name
                #:resolve-merchant)
  (:export #:classify-transaction
           #:classify-batch))

(defpackage #:expense-kernel/rollup
  (:use #:cl)
  (:export #:spend-rollup
           #:make-spend-rollup
           #:spend-rollup-currency-code
           #:spend-rollup-total-spent
           #:spend-rollup-period-start
           #:spend-rollup-period-end
           #:spend-rollup-daily-average
           #:spend-rollup-velocity-trend
           #:spend-rollup-category-breakdown
           #:spend-rollup-top-merchants
           #:spend-rollup-transaction-count
           #:compute-rollup))

(defpackage #:expense-kernel/graph
  (:use #:cl)
  (:export #:expense-graph
           #:make-expense-graph
           #:expense-graph-nodes
           #:expense-graph-edges
           #:add-node
           #:add-edge
           #:neighbors
           #:bfs
           #:dfs
           #:node-data
           #:all-nodes
           #:edges-with-label
           #:connected-component
           #:shortest-path))

(defpackage #:expense-kernel/domain
  (:use #:cl)
  (:export #:domain-node
           #:make-domain-node
           #:domain-node-id
           #:domain-node-label
           #:domain-node-parent-id
           #:domain-node-children
           #:domain-node-entity-type
           #:domain-node-attributes
           #:find-domain
           #:domain-path
           #:domain-entities
           #:*domain-tree*))

(defpackage #:expense-kernel/rules
  (:use #:cl)
  (:export #:spending-rule
           #:make-spending-rule
           #:spending-rule-id
           #:spending-rule-label
           #:spending-rule-description
           #:spending-rule-predicate
           #:spending-rule-severity
           #:spending-rule-insight-template
           #:evaluate-rules
           #:*default-rules*))

(defpackage #:expense-kernel/knowledge
  (:use #:cl)
  (:import-from #:expense-kernel/graph
                #:expense-graph
                #:make-expense-graph
                #:expense-graph-nodes
                #:expense-graph-edges
                #:add-node
                #:add-edge
                #:neighbors
                #:bfs
                #:all-nodes
                #:node-data
                #:edges-with-label)
  (:import-from #:expense-kernel/category
                #:category-node
                #:category-node-id
                #:category-node-label
                #:category-node-parent-id
                #:category-node-children
                #:walk-tree)
  (:import-from #:expense-kernel/merchant
                #:merchant-node
                #:merchant-node-id
                #:merchant-node-name
                #:merchant-node-category-id)
  (:import-from #:expense-kernel/domain
                #:domain-node
                #:domain-node-id
                #:domain-node-label
                #:domain-node-entity-type
                #:domain-node-children
                #:*domain-tree*
                #:domain-entities)
  (:export #:build-knowledge-graph
           #:enrich-graph
           #:query-related))

(defpackage #:expense-kernel/data
  (:use #:cl)
  (:import-from #:expense-kernel/category
                #:make-category-node)
  (:import-from #:expense-kernel/merchant
                #:make-merchant-node)
  (:export #:*category-tree*
           #:*merchant-patterns*))

(defpackage #:expense-kernel/api
  (:use #:cl)
  (:import-from #:expense-kernel/category
                #:category-node
                #:category-node-id
                #:category-node-label
                #:category-node-children
                #:category-node-patterns
                #:find-category
                #:walk-tree)
  (:import-from #:expense-kernel/merchant
                #:merchant-node)
  (:import-from #:expense-kernel/classify
                #:classify-transaction
                #:classify-batch)
  (:import-from #:expense-kernel/rollup
                #:compute-rollup
                #:spend-rollup
                #:spend-rollup-currency-code
                #:spend-rollup-total-spent
                #:spend-rollup-period-start
                #:spend-rollup-period-end
                #:spend-rollup-daily-average
                #:spend-rollup-velocity-trend
                #:spend-rollup-category-breakdown
                #:spend-rollup-top-merchants
                #:spend-rollup-transaction-count)
  (:import-from #:expense-kernel/domain
                #:domain-node
                #:domain-node-id
                #:domain-node-label
                #:domain-node-parent-id
                #:domain-node-children
                #:domain-node-entity-type
                #:domain-node-attributes
                #:*domain-tree*)
  (:import-from #:expense-kernel/rules
                #:evaluate-rules
                #:*default-rules*)
  (:import-from #:expense-kernel/knowledge
                #:build-knowledge-graph
                #:enrich-graph
                #:query-related)
  (:import-from #:expense-kernel/graph
                #:expense-graph-nodes
                #:expense-graph-edges
                #:all-nodes
                #:node-data
                #:neighbors)
  (:import-from #:expense-kernel/data
                #:*category-tree*
                #:*merchant-patterns*)
  (:export #:start-server
           #:stop-server))
