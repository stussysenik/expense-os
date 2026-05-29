;;;; data.lisp — Seed data for the ExpenseOS category tree and merchant patterns
;;;;
;;;; This file builds the default category hierarchy (15 categories in a tree)
;;;; and 20+ merchant patterns that map known merchants to specific categories.
;;;; Both are loaded at system startup into special variables for use by the
;;;; classification and rollup engines.

(in-package #:expense-kernel/data)

;;; --------------------------------------------------------------------------
;;; Category tree (15 categories)
;;; --------------------------------------------------------------------------
;;; Root
;;; ├── Food & Drink
;;; │   ├── Groceries
;;; │   ├── Restaurants
;;; │   ├── Coffee
;;; │   └── Fast Food
;;; ├── Transport
;;; │   ├── Public Transit
;;; │   ├── Fuel
;;; │   └── Rideshare
;;; ├── Housing
;;; │   ├── Rent
;;; │   └── Utilities
;;; ├── Shopping
;;; │   ├── Clothing
;;; │   └── Electronics
;;; ├── Entertainment
;;; │   ├── Streaming
;;; │   └── Events
;;; └── Uncategorized

(defparameter *category-tree*
  (make-category-node
   :id :root
   :label "Root"
   :parent-id nil
   :children
   (list
    ;; ── Food & Drink ──────────────────────────────────────────────
    (make-category-node
     :id :food-and-drink
     :label "Food & Drink"
     :parent-id :root
     :children
     (list
      (make-category-node
       :id :food-groceries
       :label "Groceries"
       :parent-id :food-and-drink
       :patterns '("albert" "billa" "lidl" "kaufland" "tesco" "penny"))
      (make-category-node
       :id :food-restaurants
       :label "Restaurants"
       :parent-id :food-and-drink
       :patterns '("restaurace" "restaurant" "bistro" "pizzeria"))
      (make-category-node
       :id :food-coffee
       :label "Coffee"
       :parent-id :food-and-drink
       :patterns '("starbucks" "costa" "kavarna" "cafe"))
      (make-category-node
       :id :food-fast-food
       :label "Fast Food"
       :parent-id :food-and-drink
       :patterns '("mcdonalds" "kfc" "burger king" "subway"))))

    ;; ── Transport ─────────────────────────────────────────────────
    (make-category-node
     :id :transport
     :label "Transport"
     :parent-id :root
     :children
     (list
      (make-category-node
       :id :transport-public-transit
       :label "Public Transit"
       :parent-id :transport
       :patterns '("dpp" "pid" "jizdenka" "metro"))
      (make-category-node
       :id :transport-fuel
       :label "Fuel"
       :parent-id :transport
       :patterns '("benzina" "mol" "shell" "omv" "tankovna"))
      (make-category-node
       :id :transport-rideshare
       :label "Rideshare"
       :parent-id :transport
       :patterns '("bolt" "uber" "liftago"))))

    ;; ── Housing ───────────────────────────────────────────────────
    (make-category-node
     :id :housing
     :label "Housing"
     :parent-id :root
     :children
     (list
      (make-category-node
       :id :housing-rent
       :label "Rent"
       :parent-id :housing
       :patterns '("najem" "rent"))
      (make-category-node
       :id :housing-utilities
       :label "Utilities"
       :parent-id :housing
       :patterns '("cez" "prazske vodovody" "innogy" "pre"))))

    ;; ── Shopping ──────────────────────────────────────────────────
    (make-category-node
     :id :shopping
     :label "Shopping"
     :parent-id :root
     :children
     (list
      (make-category-node
       :id :shopping-clothing
       :label "Clothing"
       :parent-id :shopping
       :patterns '("zara" "h&m" "reserved" "decathlon"))
      (make-category-node
       :id :shopping-electronics
       :label "Electronics"
       :parent-id :shopping
       :patterns '("alza" "czc" "datart" "mall.cz"))))

    ;; ── Entertainment ─────────────────────────────────────────────
    (make-category-node
     :id :entertainment
     :label "Entertainment"
     :parent-id :root
     :children
     (list
      (make-category-node
       :id :entertainment-streaming
       :label "Streaming"
       :parent-id :entertainment
       :patterns '("netflix" "spotify" "hbo" "apple"))
      (make-category-node
       :id :entertainment-events
       :label "Events"
       :parent-id :entertainment
       :patterns '("ticketmaster" "goout" "vstupenky"))))

    ;; ── Uncategorized ─────────────────────────────────────────────
    (make-category-node
     :id :uncategorized
     :label "Uncategorized"
     :parent-id :root)))
  "The default hierarchical category tree for expense classification.")

;;; --------------------------------------------------------------------------
;;; Merchant patterns (20+ merchants)
;;; --------------------------------------------------------------------------

(defparameter *merchant-patterns*
  (list
   ;; Groceries
   (make-merchant-node :id :merchant-albert
                       :name "Albert"
                       :category-id :food-groceries
                       :aliases '("albert"))
   (make-merchant-node :id :merchant-billa
                       :name "Billa"
                       :category-id :food-groceries
                       :aliases '("billa"))
   (make-merchant-node :id :merchant-lidl
                       :name "Lidl"
                       :category-id :food-groceries
                       :aliases '("lidl"))
   (make-merchant-node :id :merchant-kaufland
                       :name "Kaufland"
                       :category-id :food-groceries
                       :aliases '("kaufland"))
   (make-merchant-node :id :merchant-tesco
                       :name "Tesco"
                       :category-id :food-groceries
                       :aliases '("tesco"))

   ;; Coffee
   (make-merchant-node :id :merchant-starbucks
                       :name "Starbucks"
                       :category-id :food-coffee
                       :aliases '("starbucks"))
   (make-merchant-node :id :merchant-costa
                       :name "Costa Coffee"
                       :category-id :food-coffee
                       :aliases '("costa coffee" "costa"))

   ;; Fast Food
   (make-merchant-node :id :merchant-mcdonalds
                       :name "McDonald's"
                       :category-id :food-fast-food
                       :aliases '("mcdonalds" "mcdonald"))
   (make-merchant-node :id :merchant-kfc
                       :name "KFC"
                       :category-id :food-fast-food
                       :aliases '("kfc"))
   (make-merchant-node :id :merchant-subway
                       :name "Subway"
                       :category-id :food-fast-food
                       :aliases '("subway"))

   ;; Transport
   (make-merchant-node :id :merchant-dpp
                       :name "DPP"
                       :category-id :transport-public-transit
                       :aliases '("dpp" "dopravni podnik"))
   (make-merchant-node :id :merchant-bolt
                       :name "Bolt"
                       :category-id :transport-rideshare
                       :aliases '("bolt"))
   (make-merchant-node :id :merchant-uber
                       :name "Uber"
                       :category-id :transport-rideshare
                       :aliases '("uber"))
   (make-merchant-node :id :merchant-benzina
                       :name "Benzina"
                       :category-id :transport-fuel
                       :aliases '("benzina"))
   (make-merchant-node :id :merchant-shell
                       :name "Shell"
                       :category-id :transport-fuel
                       :aliases '("shell"))

   ;; Housing
   (make-merchant-node :id :merchant-cez
                       :name "CEZ"
                       :category-id :housing-utilities
                       :aliases '("cez" "ceska energeticka"))
   (make-merchant-node :id :merchant-innogy
                       :name "Innogy"
                       :category-id :housing-utilities
                       :aliases '("innogy"))

   ;; Shopping
   (make-merchant-node :id :merchant-alza
                       :name "Alza"
                       :category-id :shopping-electronics
                       :aliases '("alza"))
   (make-merchant-node :id :merchant-zara
                       :name "Zara"
                       :category-id :shopping-clothing
                       :aliases '("zara"))
   (make-merchant-node :id :merchant-decathlon
                       :name "Decathlon"
                       :category-id :shopping-clothing
                       :aliases '("decathlon"))
   (make-merchant-node :id :merchant-reserved
                       :name "Reserved"
                       :category-id :shopping-clothing
                       :aliases '("reserved"))

   ;; Entertainment
   (make-merchant-node :id :merchant-netflix
                       :name "Netflix"
                       :category-id :entertainment-streaming
                       :aliases '("netflix"))
   (make-merchant-node :id :merchant-spotify
                       :name "Spotify"
                       :category-id :entertainment-streaming
                       :aliases '("spotify"))
   (make-merchant-node :id :merchant-goout
                       :name "GoOut"
                       :category-id :entertainment-events
                       :aliases '("goout")))
  "List of known merchant-node patterns for transaction classification.
   Each merchant maps to exactly one category in the tree.")
