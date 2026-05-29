;;;; api.lisp — Hunchentoot HTTP server exposing the ExpenseOS kernel
;;;;
;;;; Endpoints:
;;;;   GET  /health                       — service health check
;;;;   POST /classify                     — classify transactions into categories
;;;;   POST /rollup                       — compute spend rollup for a period
;;;;   GET  /categories                   — return the full category tree as nested JSON
;;;;   GET  /domains                      — return the domain ontology tree as nested JSON
;;;;   POST /insights                     — evaluate spending rules and return fired insights
;;;;   GET  /knowledge-graph              — return full knowledge graph (nodes + edges)
;;;;   GET  /knowledge-graph/related/:id  — return entities related to a given ID (2 hops)
;;;;
;;;; All JSON keys use camelCase for TypeScript compatibility.
;;;; The server is stateless; category tree and merchant patterns are loaded
;;;; at startup from *category-tree* and *merchant-patterns*.

(in-package #:expense-kernel/api)

;;; --------------------------------------------------------------------------
;;; JSON configuration — camelCase keys for TypeScript compatibility
;;; --------------------------------------------------------------------------

;; cl-json converts Lisp symbols to JSON keys.  By default it uses camelCase
;; which is what we want (e.g., :CATEGORY-ID → "categoryId").  We explicitly
;; set the name encoder/decoder to ensure consistent behavior.

(setf json:*json-identifier-name-to-lisp* #'json:camel-case-to-lisp)
(setf json:*lisp-identifier-name-to-json* #'json:lisp-to-camel-case)

;;; --------------------------------------------------------------------------
;;; Server state
;;; --------------------------------------------------------------------------

(defvar *server* nil
  "The running Hunchentoot acceptor, or NIL if not started.")

;;; --------------------------------------------------------------------------
;;; Helpers
;;; --------------------------------------------------------------------------

(defun read-json-body ()
  "Read and decode the JSON body from the current Hunchentoot request.
   Returns a Lisp structure (alist/list).  Signals an error on malformed JSON."
  (let ((body (hunchentoot:raw-post-data :force-text t)))
    (when (and body (> (length body) 0))
      (json:decode-json-from-string body))))

(defun json-response (data &key (status 200))
  "Encode DATA as JSON and return it as the Hunchentoot response.
   Sets content-type to application/json and the given HTTP status code.
   DATA should be an alist representing a JSON object."
  (setf (hunchentoot:content-type*) "application/json")
  (setf (hunchentoot:return-code*) status)
  (json:encode-json-alist-to-string data))

(defun error-response (message &key (status 400))
  "Return an error JSON response with the given MESSAGE and HTTP STATUS."
  (json-response (list (cons :error message)
                       (cons :status status))
                 :status status))

;;; --------------------------------------------------------------------------
;;; Keyword conversion helpers
;;; --------------------------------------------------------------------------

(defun keyword-to-string (kw)
  "Convert a keyword like :FOOD-GROCERIES to a lowercase hyphenated string."
  (string-downcase (symbol-name kw)))

;;; --------------------------------------------------------------------------
;;; Category tree → JSON
;;; --------------------------------------------------------------------------

(defun category-node-to-alist (node)
  "Convert a category-node to a nested alist suitable for JSON encoding."
  (list (cons :id (keyword-to-string (category-node-id node)))
        (cons :label (category-node-label node))
        (cons :patterns (category-node-patterns node))
        (cons :children (mapcar #'category-node-to-alist
                                (category-node-children node)))))

;;; --------------------------------------------------------------------------
;;; Transaction alist → JSON-ready alist (keyword ids → strings)
;;; --------------------------------------------------------------------------

(defun transaction-to-json-alist (txn)
  "Convert a classified transaction alist to a JSON-friendly alist.
   Converts keyword category-id to a string."
  (let ((result '()))
    (dolist (pair txn)
      (let ((key (car pair))
            (val (cdr pair)))
        (push (cons key
                    (cond
                      ((and (eq key :category-id) (keywordp val))
                       (keyword-to-string val))
                      (t val)))
              result)))
    (nreverse result)))

;;; --------------------------------------------------------------------------
;;; Route handlers
;;; --------------------------------------------------------------------------

(defun handle-health ()
  "GET /health — service health check."
  (json-response (list (cons :status "ok")
                       (cons :service "expense-kernel"))))

(defun handle-classify ()
  "POST /classify — classify transactions.
   Expects JSON body: {\"transactions\":[...]}"
  (handler-case
      (let* ((body (read-json-body))
             (transactions (cdr (assoc :transactions body))))
        (if (null transactions)
            (error-response "Missing or empty 'transactions' array")
            (let ((classified (classify-batch transactions
                                              *category-tree*
                                              *merchant-patterns*)))
              (json-response
               (list (cons :transactions
                           (mapcar #'transaction-to-json-alist classified)))))))
    (error (e)
      (error-response (format nil "Classification error: ~A" e)))))

(defun handle-rollup ()
  "POST /rollup — compute spend rollup.
   Expects JSON body: {\"transactions\":[...],\"periodStart\":\"...\",\"periodEnd\":\"...\"}"
  (handler-case
      (let* ((body (read-json-body))
             (transactions (cdr (assoc :transactions body)))
             (period-start (cdr (assoc :period-start body)))
             (period-end   (cdr (assoc :period-end body))))
        (if (or (null transactions) (null period-start) (null period-end))
            (error-response "Missing required fields: transactions, periodStart, periodEnd")
            ;; First classify, then rollup
            (let* ((classified (classify-batch transactions
                                               *category-tree*
                                               *merchant-patterns*))
                   (rollup (compute-rollup classified period-start period-end)))
              (json-response
               (list (cons :currency-code (spend-rollup-currency-code rollup))
                     (cons :total-spent (spend-rollup-total-spent rollup))
                     (cons :period-start (spend-rollup-period-start rollup))
                     (cons :period-end (spend-rollup-period-end rollup))
                     (cons :daily-average (spend-rollup-daily-average rollup))
                     (cons :velocity-trend (keyword-to-string
                                            (spend-rollup-velocity-trend rollup)))
                     (cons :category-breakdown
                           (mapcar (lambda (entry)
                                     (list (cons :id (keyword-to-string
                                                      (cdr (assoc :id entry))))
                                           (cons :label (cdr (assoc :label entry)))
                                           (cons :total (cdr (assoc :total entry)))
                                           (cons :transaction-count
                                                 (cdr (assoc :transaction-count entry)))
                                           (cons :percentage
                                                 (cdr (assoc :percentage entry)))))
                                   (spend-rollup-category-breakdown rollup)))
                     (cons :top-merchants
                           (mapcar (lambda (entry)
                                     (list (cons :name (cdr (assoc :name entry)))
                                           (cons :total (cdr (assoc :total entry)))))
                                   (spend-rollup-top-merchants rollup)))
                     (cons :transaction-count
                           (spend-rollup-transaction-count rollup)))))))
    (error (e)
      (error-response (format nil "Rollup error: ~A" e)))))

(defun handle-categories ()
  "GET /categories — return the full category tree as nested JSON."
  (json-response (category-node-to-alist *category-tree*)))

;;; --------------------------------------------------------------------------
;;; Domain ontology → JSON
;;; --------------------------------------------------------------------------

(defun domain-node-to-alist (node)
  "Convert a domain-node to a nested alist suitable for JSON encoding."
  (list (cons :id          (keyword-to-string (domain-node-id node)))
        (cons :label       (domain-node-label node))
        (cons :parent-id   (when (domain-node-parent-id node)
                             (keyword-to-string (domain-node-parent-id node))))
        (cons :entity-type (when (domain-node-entity-type node)
                             (keyword-to-string (domain-node-entity-type node))))
        (cons :attributes  (mapcar (lambda (pair)
                                     (cons (keyword-to-string (car pair))
                                           (cdr pair)))
                                   (domain-node-attributes node)))
        (cons :children    (mapcar #'domain-node-to-alist
                                   (domain-node-children node)))))

;;; --------------------------------------------------------------------------
;;; Knowledge graph → JSON
;;; --------------------------------------------------------------------------

(defun graph-to-alist (graph)
  "Convert an expense-graph to a JSON-friendly alist with :nodes and :edges lists."
  (let ((nodes '())
        (edges '()))
    ;; Collect nodes
    (maphash (lambda (id data)
               (push (list (cons :id   (if (keywordp id)
                                           (keyword-to-string id)
                                           (format nil "~A" id)))
                           (cons :data (mapcar (lambda (pair)
                                                 (cons (car pair)
                                                       (if (keywordp (cdr pair))
                                                           (keyword-to-string (cdr pair))
                                                           (cdr pair))))
                                               data)))
                     nodes))
             (expense-graph-nodes graph))
    ;; Collect edges
    (maphash (lambda (from edge-list)
               (dolist (edge edge-list)
                 (let ((to    (car edge))
                       (label (cdr edge)))
                   (push (list (cons :from  (if (keywordp from)
                                                (keyword-to-string from)
                                                (format nil "~A" from)))
                               (cons :to    (if (keywordp to)
                                                (keyword-to-string to)
                                                (format nil "~A" to)))
                               (cons :label (cond
                                              ((stringp label) label)
                                              ((keywordp label) (keyword-to-string label))
                                              (t (format nil "~A" label)))))
                         edges))))
             (expense-graph-edges graph))
    (list (cons :nodes nodes)
          (cons :edges edges))))

;;; --------------------------------------------------------------------------
;;; New route handlers
;;; --------------------------------------------------------------------------

(defun handle-domains ()
  "GET /domains — return the domain ontology tree as nested JSON."
  (json-response (domain-node-to-alist *domain-tree*)))

(defun handle-insights ()
  "POST /insights — evaluate spending rules and return fired insights.
   Expects JSON body:
     {\"categoryBreakdown\": [{\"id\": \"food-groceries\", \"total\": 1000}, ...],
      \"velocityTrend\": \"increasing\",
      \"totalSpent\": 5000}"
  (handler-case
      (let* ((body          (read-json-body))
             (breakdown-raw (cdr (assoc :category-breakdown body)))
             (velocity-raw  (cdr (assoc :velocity-trend body)))
             (total-spent   (cdr (assoc :total-spent body))))
        ;; Convert breakdown from list of alists with string ids → keyword ids
        (let* ((breakdown (mapcar (lambda (entry)
                                    (cons (intern (string-upcase
                                                   (substitute #\- #\-
                                                    (cdr (assoc :id entry))))
                                                  :keyword)
                                          (or (cdr (assoc :total entry)) 0)))
                                  (or breakdown-raw '())))
               (velocity  (when (and velocity-raw (stringp velocity-raw))
                            (intern (string-upcase velocity-raw) :keyword)))
               (context   (list (cons :category-breakdown breakdown)
                                (cons :velocity-trend     velocity)
                                (cons :total-spent        (or total-spent 0))))
               (insights  (evaluate-rules *default-rules* context)))
          (json-response
           (list (cons :insights
                       (mapcar (lambda (entry)
                                 (list (cons :rule-id  (keyword-to-string
                                                         (cdr (assoc :rule-id entry))))
                                       (cons :label    (cdr (assoc :label entry)))
                                       (cons :severity (keyword-to-string
                                                         (cdr (assoc :severity entry))))
                                       (cons :message  (cdr (assoc :message entry)))))
                               insights))
                 (cons :count (length insights))))))
    (error (e)
      (error-response (format nil "Insights error: ~A" e)))))

(defvar *cached-knowledge-graph* nil
  "Lazily cached knowledge graph built from *category-tree* and *merchant-patterns*.")

(defun get-knowledge-graph ()
  "Return (or lazily build) the cached knowledge graph."
  (unless *cached-knowledge-graph*
    (setf *cached-knowledge-graph*
          (build-knowledge-graph *category-tree* *merchant-patterns*)))
  *cached-knowledge-graph*)

(defun handle-knowledge-graph ()
  "GET /knowledge-graph — return nodes and edges of the full knowledge graph."
  (json-response (graph-to-alist (get-knowledge-graph))))

(defun handle-knowledge-graph-related (id-string)
  "GET /knowledge-graph/related/:id — return entities related to a given ID (2 hops)."
  (handler-case
      (let* ((graph   (get-knowledge-graph))
             (node-id (intern (string-upcase id-string) :keyword))
             (related (query-related graph node-id :max-hops 2)))
        (json-response
         (list (cons :id      id-string)
               (cons :related
                     (mapcar (lambda (entry)
                               (let ((rel-id   (cdr (assoc :id entry)))
                                     (rel-data (cdr (assoc :data entry)))
                                     (rel-edge (cdr (assoc :edge-label entry)))
                                     (rel-hops (cdr (assoc :hops entry))))
                                 (list (cons :id        (if (keywordp rel-id)
                                                            (keyword-to-string rel-id)
                                                            (format nil "~A" rel-id)))
                                       (cons :edge-label (cond
                                                           ((stringp rel-edge) rel-edge)
                                                           ((keywordp rel-edge)
                                                            (keyword-to-string rel-edge))
                                                           (t (format nil "~A" rel-edge))))
                                       (cons :hops      rel-hops)
                                       (cons :type      (let ((type-entry (assoc :type rel-data)))
                                                          (if type-entry
                                                              (keyword-to-string (cdr type-entry))
                                                              "unknown")))
                                       (cons :label     (let ((lbl-entry (assoc :label rel-data)))
                                                          (if lbl-entry (cdr lbl-entry) ""))))))
                             related)))))
    (error (e)
      (error-response (format nil "Knowledge graph error: ~A" e)))))

;;; --------------------------------------------------------------------------
;;; Route dispatch
;;; --------------------------------------------------------------------------

(defclass kernel-acceptor (hunchentoot:acceptor)
  ()
  (:documentation "Custom acceptor for the expense-kernel HTTP server."))

(defun uri-prefix-p (uri prefix)
  "Return the suffix string after PREFIX in URI, or NIL if URI does not start with PREFIX."
  (when (and (>= (length uri) (length prefix))
             (string= uri prefix :end1 (length prefix)))
    (subseq uri (length prefix))))

(defmethod hunchentoot:acceptor-dispatch-request ((acceptor kernel-acceptor) request)
  "Route incoming requests to the appropriate handler based on URI and method."
  (let ((uri (hunchentoot:request-uri request))
        (method (hunchentoot:request-method request)))
    (cond
      ;; GET /health
      ((and (eq method :get)
            (string= uri "/health"))
       (handle-health))

      ;; POST /classify
      ((and (eq method :post)
            (string= uri "/classify"))
       (handle-classify))

      ;; POST /rollup
      ((and (eq method :post)
            (string= uri "/rollup"))
       (handle-rollup))

      ;; GET /categories
      ((and (eq method :get)
            (string= uri "/categories"))
       (handle-categories))

      ;; GET /domains
      ((and (eq method :get)
            (string= uri "/domains"))
       (handle-domains))

      ;; POST /insights
      ((and (eq method :post)
            (string= uri "/insights"))
       (handle-insights))

      ;; GET /knowledge-graph/related/:id  (must be checked before /knowledge-graph)
      ((and (eq method :get)
            (uri-prefix-p uri "/knowledge-graph/related/"))
       (let ((id-string (uri-prefix-p uri "/knowledge-graph/related/")))
         (if (and id-string (> (length id-string) 0))
             (handle-knowledge-graph-related id-string)
             (error-response "Missing id parameter" :status 400))))

      ;; GET /knowledge-graph
      ((and (eq method :get)
            (string= uri "/knowledge-graph"))
       (handle-knowledge-graph))

      ;; 404 for everything else
      (t
       (error-response (format nil "Not found: ~A ~A" method uri)
                       :status 404)))))

;;; --------------------------------------------------------------------------
;;; Server lifecycle
;;; --------------------------------------------------------------------------

(defun start-server (&key (port 4100))
  "Start the expense-kernel HTTP server on PORT.
   Prints a startup banner and blocks (keeps SBCL alive for interactive use)."
  (when *server*
    (format t "~&Server already running — stopping first.~%")
    (stop-server))
  (setf *server*
        (hunchentoot:start
         (make-instance 'kernel-acceptor
                        :port port
                        :address "0.0.0.0")))
  (format t "~&expense-kernel listening on port ~D~%" port)
  (force-output)
  ;; Keep the process alive when run from the command line
  (handler-case
      (loop (sleep 1))
    (condition () nil)))

(defun stop-server ()
  "Stop the running expense-kernel HTTP server."
  (when *server*
    (hunchentoot:stop *server*)
    (setf *server* nil)
    (format t "~&expense-kernel stopped.~%")))
