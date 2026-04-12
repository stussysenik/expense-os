;;;; graph.lisp — Generic adjacency-list graph for entity relationships
;;;;
;;;; The expense graph connects: accounts → transactions → merchants → categories.
;;;; This enables relational queries like "all transactions from account X in
;;;; category Y" by traversing the graph with BFS or DFS.
;;;;
;;;; Nodes are stored in a hash-table (id → data).
;;;; Edges are stored in a hash-table (id → list of (neighbor-id . label)).

(in-package #:expense-kernel/graph)

;;; --------------------------------------------------------------------------
;;; Struct
;;; --------------------------------------------------------------------------

(defstruct expense-graph
  "A directed labelled graph using adjacency lists.
   NODES maps id → arbitrary node data.
   EDGES maps id → list of (neighbor-id . edge-label)."
  (nodes (make-hash-table :test 'equal))
  (edges (make-hash-table :test 'equal)))

;;; --------------------------------------------------------------------------
;;; Mutation
;;; --------------------------------------------------------------------------

(defun add-node (graph id data)
  "Add or update a node in GRAPH with the given ID and DATA."
  (setf (gethash id (expense-graph-nodes graph)) data)
  graph)

(defun add-edge (graph from to label)
  "Add a directed edge from FROM to TO with LABEL in GRAPH.
   Does not check for duplicates."
  (push (cons to label)
        (gethash from (expense-graph-edges graph) '()))
  graph)

;;; --------------------------------------------------------------------------
;;; Query
;;; --------------------------------------------------------------------------

(defun neighbors (graph id)
  "Return the list of (neighbor-id . edge-label) for ID in GRAPH."
  (gethash id (expense-graph-edges graph) '()))

;;; --------------------------------------------------------------------------
;;; Traversal
;;; --------------------------------------------------------------------------

(defun bfs (graph start-id visit-fn)
  "Breadth-first search from START-ID.  VISIT-FN is called with (id data)
   for each visited node.  Returns the list of visited ids in BFS order."
  (let ((visited (make-hash-table :test 'equal))
        (queue (list start-id))
        (result '()))
    (setf (gethash start-id visited) t)
    (loop while queue do
      (let* ((current (pop queue))
             (data (gethash current (expense-graph-nodes graph))))
        (push current result)
        (funcall visit-fn current data)
        (dolist (edge (neighbors graph current))
          (let ((neighbor (car edge)))
            (unless (gethash neighbor visited)
              (setf (gethash neighbor visited) t)
              (setf queue (append queue (list neighbor))))))))
    (nreverse result)))

(defun dfs (graph start-id visit-fn)
  "Depth-first search from START-ID.  VISIT-FN is called with (id data)
   for each visited node.  Returns the list of visited ids in DFS order."
  (let ((visited (make-hash-table :test 'equal))
        (result '()))
    (labels ((visit (id)
               (unless (gethash id visited)
                 (setf (gethash id visited) t)
                 (let ((data (gethash id (expense-graph-nodes graph))))
                   (push id result)
                   (funcall visit-fn id data))
                 (dolist (edge (neighbors graph id))
                   (visit (car edge))))))
      (visit start-id))
    (nreverse result)))

;;; --------------------------------------------------------------------------
;;; Extended utilities
;;; --------------------------------------------------------------------------

(defun node-data (graph id)
  "Retrieve the data stored for node ID in GRAPH.
   Returns NIL if the node does not exist."
  (gethash id (expense-graph-nodes graph)))

(defun all-nodes (graph)
  "Return a list of all node IDs present in GRAPH."
  (let ((ids '()))
    (maphash (lambda (id _data)
               (declare (ignore _data))
               (push id ids))
             (expense-graph-nodes graph))
    ids))

(defun edges-with-label (graph label)
  "Return a list of (from . to) pairs for every edge in GRAPH whose label
   matches LABEL (compared with EQUAL)."
  (let ((result '()))
    (maphash (lambda (from edge-list)
               (dolist (edge edge-list)
                 (when (equal (cdr edge) label)
                   (push (cons from (car edge)) result))))
             (expense-graph-edges graph))
    result))

(defun connected-component (graph start-id)
  "Return all node IDs reachable from START-ID (including START-ID itself)
   using BFS.  Treats the graph as undirected for reachability purposes."
  (bfs graph start-id (lambda (_id _data)
                         (declare (ignore _id _data))
                         nil)))

(defun shortest-path (graph start-id end-id)
  "BFS-based shortest path from START-ID to END-ID.
   Returns a list of node IDs forming the path, or NIL if unreachable."
  (when (equal start-id end-id)
    (return-from shortest-path (list start-id)))
  (let ((visited (make-hash-table :test 'equal))
        (parent  (make-hash-table :test 'equal))
        (queue   (list start-id)))
    (setf (gethash start-id visited) t)
    (loop while queue do
      (let ((current (pop queue)))
        (dolist (edge (neighbors graph current))
          (let ((neighbor (car edge)))
            (unless (gethash neighbor visited)
              (setf (gethash neighbor visited) t)
              (setf (gethash neighbor parent) current)
              (when (equal neighbor end-id)
                ;; Reconstruct path by following parent pointers
                (let ((path (list end-id)))
                  (loop for node = (gethash (car path) parent)
                        while node do
                    (push node path)
                    (when (equal node start-id)
                      (return-from shortest-path path)))
                  (return-from shortest-path nil)))
              (setf queue (append queue (list neighbor))))))))
    nil))
