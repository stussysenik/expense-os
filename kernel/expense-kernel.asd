;;;; expense-kernel.asd — ASDF system definition for ExpenseOS domain kernel

(asdf:defsystem #:expense-kernel
  :description "Common Lisp domain kernel for ExpenseOS — transaction classification and spend rollups"
  :author "ExpenseOS"
  :license "MIT"
  :version "0.1.0"
  :depends-on (#:hunchentoot #:cl-json)
  :serial t
  :pathname "src"
  :components ((:file "packages")
               (:file "category")
               (:file "merchant")
               (:file "classify")
               (:file "rollup")
               (:file "graph")
               (:file "domain")
               (:file "rules")
               (:file "knowledge")
               (:file "data")
               (:file "api")))

(asdf:defsystem #:expense-kernel/test
  :description "Tests for expense-kernel"
  :depends-on (#:expense-kernel #:fiveam)
  :serial t
  :pathname "test"
  :components ((:file "category-test")
               (:file "classify-test")
               (:file "rollup-test")))
