;; Book Publishing Platform Smart Contract
;; A decentralized platform for authors to publish books as NFTs and earn automated royalties

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-price (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-invalid-royalty (err u106))
(define-constant err-not-author (err u107))
(define-constant err-book-not-for-sale (err u108))
(define-constant err-invalid-parameters (err u109))
(define-constant err-transfer-failed (err u110))

;; Platform settings
(define-constant platform-fee u5) ;; 5% platform fee
(define-constant max-royalty-percentage u50) ;; Maximum 50% royalty
(define-constant min-book-price u1000000) ;; Minimum price 1 STX

;; Data Variables
(define-data-var next-book-id uint u1)
(define-data-var total-authors uint u0)
(define-data-var platform-earnings uint u0)

;; Data Maps
(define-map authors
  principal
  {
    author-name: (string-ascii 100),
    bio: (string-utf8 500),
    total-books: uint,
    total-earnings: uint,
    registered-at: uint
  }
)

(define-map books
  uint
  {
    title: (string-utf8 200),
    author: principal,
    description: (string-utf8 1000),
    genre: (string-ascii 50),
    isbn: (string-ascii 20),
    cover-uri: (string-utf8 256),
    page-count: uint,
    price: uint,
    royalty-percentage: uint,
    total-sales: uint,
    published-at: uint,
    for-sale: bool
  }
)

(define-map book-ownership
  uint
  principal
)

(define-map author-book-list
  { author: principal, index: uint }
  uint
)

(define-map purchase-history
  { book-id: uint, purchase-index: uint }
  {
    buyer: principal,
    seller: principal,
    price: uint,
    royalty-paid: uint,
    purchased-at: uint
  }
)

(define-map book-purchase-count
  uint
  uint
)

;; Private Functions

(define-private (calculate-royalty (price uint) (royalty-percentage uint))
  (/ (* price royalty-percentage) u100)
)

(define-private (calculate-platform-fee (price uint))
  (/ (* price platform-fee) u100)
)

(define-private (calculate-author-payment (price uint) (royalty uint) (platform-fee-amount uint))
  (- (- price royalty) platform-fee-amount)
)

(define-private (is-valid-royalty (percentage uint))
  (and (>= percentage u0) (<= percentage max-royalty-percentage))
)

(define-private (is-valid-price (price uint))
  (>= price min-book-price)
)

;; Read-Only Functions

(define-read-only (get-author (author-address principal))
  (map-get? authors author-address)
)

(define-read-only (get-book (book-id uint))
  (map-get? books book-id)
)

(define-read-only (get-book-owner (book-id uint))
  (map-get? book-ownership book-id)
)

(define-read-only (get-author-book-by-index (author principal) (index uint))
  (map-get? author-book-list { author: author, index: index })
)

(define-read-only (get-purchase-history (book-id uint) (purchase-index uint))
  (map-get? purchase-history { book-id: book-id, purchase-index: purchase-index })
)

(define-read-only (get-book-purchase-count (book-id uint))
  (default-to u0 (map-get? book-purchase-count book-id))
)

(define-read-only (get-total-books)
  (- (var-get next-book-id) u1)
)

(define-read-only (get-total-authors)
  (var-get total-authors)
)

(define-read-only (get-platform-earnings)
  (var-get platform-earnings)
)

(define-read-only (is-author-registered (author-address principal))
  (is-some (map-get? authors author-address))
)

(define-read-only (calculate-purchase-breakdown (price uint) (royalty-percentage uint))
  (let
    (
      (royalty (calculate-royalty price royalty-percentage))
      (platform-fee-amount (calculate-platform-fee price))
      (seller-payment (calculate-author-payment price royalty platform-fee-amount))
    )
    {
      royalty: royalty,
      platform-fee: platform-fee-amount,
      seller-payment: seller-payment,
      total: price
    }
  )
)

;; Public Functions

(define-public (register-author (author-name (string-ascii 100)) (bio (string-utf8 500)))
  (let
    (
      (sender tx-sender)
    )
    (asserts! (is-none (map-get? authors sender)) err-already-exists)
    (asserts! (> (len author-name) u0) err-invalid-parameters)
    (map-set authors sender
      {
        author-name: author-name,
        bio: bio,
        total-books: u0,
        total-earnings: u0,
        registered-at: stacks-block-height
      }
    )
    (var-set total-authors (+ (var-get total-authors) u1))
    (ok true)
  )
)

(define-public (publish-book 
  (title (string-utf8 200))
  (description (string-utf8 1000))
  (genre (string-ascii 50))
  (isbn (string-ascii 20))
  (cover-uri (string-utf8 256))
  (page-count uint)
  (price uint)
  (royalty-percentage uint)
)
  (let
    (
      (sender tx-sender)
      (book-id (var-get next-book-id))
      (author-data (unwrap! (map-get? authors sender) err-not-author))
    )
    (asserts! (> (len title) u0) err-invalid-parameters)
    (asserts! (> page-count u0) err-invalid-parameters)
    (asserts! (is-valid-price price) err-invalid-price)
    (asserts! (is-valid-royalty royalty-percentage) err-invalid-royalty)
    
    (map-set books book-id
      {
        title: title,
        author: sender,
        description: description,
        genre: genre,
        isbn: isbn,
        cover-uri: cover-uri,
        page-count: page-count,
        price: price,
        royalty-percentage: royalty-percentage,
        total-sales: u0,
        published-at: stacks-block-height,
        for-sale: true
      }
    )
    
    (map-set book-ownership book-id sender)
    (map-set author-book-list 
      { author: sender, index: (get total-books author-data) }
      book-id
    )
    (map-set book-purchase-count book-id u0)
    
    (map-set authors sender
      (merge author-data { total-books: (+ (get total-books author-data) u1) })
    )
    
    (var-set next-book-id (+ book-id u1))
    (ok book-id)
  )
)

(define-public (purchase-book (book-id uint))
  (let
    (
      (buyer tx-sender)
      (book-data (unwrap! (map-get? books book-id) err-not-found))
      (current-owner (unwrap! (map-get? book-ownership book-id) err-not-found))
      (author (get author book-data))
      (price (get price book-data))
      (royalty-percentage (get royalty-percentage book-data))
      (royalty-amount (calculate-royalty price royalty-percentage))
      (platform-fee-amount (calculate-platform-fee price))
      (seller-amount (calculate-author-payment price royalty-amount platform-fee-amount))
      (author-data (unwrap! (map-get? authors author) err-not-found))
      (purchase-count (get-book-purchase-count book-id))
    )
    (asserts! (get for-sale book-data) err-book-not-for-sale)
    (asserts! (not (is-eq buyer current-owner)) err-unauthorized)
    
    ;; Transfer payment to seller
    (unwrap! (stx-transfer? seller-amount buyer current-owner) err-transfer-failed)
    
    ;; Transfer royalty to original author if different from seller
    (if (not (is-eq author current-owner))
      (unwrap! (stx-transfer? royalty-amount buyer author) err-transfer-failed)
      true
    )
    
    ;; Transfer platform fee to contract
    (unwrap! (stx-transfer? platform-fee-amount buyer (as-contract tx-sender)) err-transfer-failed)
    
    ;; Update book ownership
    (map-set book-ownership book-id buyer)
    
    ;; Update book sales count
    (map-set books book-id
      (merge book-data { total-sales: (+ (get total-sales book-data) u1) })
    )
    
    ;; Update author earnings
    (map-set authors author
      (merge author-data { total-earnings: (+ (get total-earnings author-data) royalty-amount) })
    )
    
    ;; Record purchase history
    (map-set purchase-history
      { book-id: book-id, purchase-index: purchase-count }
      {
        buyer: buyer,
        seller: current-owner,
        price: price,
        royalty-paid: royalty-amount,
        purchased-at: stacks-block-height
      }
    )
    
    (map-set book-purchase-count book-id (+ purchase-count u1))
    (var-set platform-earnings (+ (var-get platform-earnings) platform-fee-amount))
    
    (ok true)
  )
)

(define-public (transfer-book (book-id uint) (recipient principal))
  (let
    (
      (sender tx-sender)
      (current-owner (unwrap! (map-get? book-ownership book-id) err-not-found))
    )
    (asserts! (is-eq sender current-owner) err-unauthorized)
    (asserts! (not (is-eq sender recipient)) err-invalid-parameters)
    (map-set book-ownership book-id recipient)
    (ok true)
  )
)

(define-public (update-book-price (book-id uint) (new-price uint))
  (let
    (
      (sender tx-sender)
      (book-data (unwrap! (map-get? books book-id) err-not-found))
      (current-owner (unwrap! (map-get? book-ownership book-id) err-not-found))
    )
    (asserts! (is-eq sender current-owner) err-unauthorized)
    (asserts! (is-valid-price new-price) err-invalid-price)
    (map-set books book-id
      (merge book-data { price: new-price })
    )
    (ok true)
  )
)

(define-public (update-book-sale-status (book-id uint) (for-sale bool))
  (let
    (
      (sender tx-sender)
      (book-data (unwrap! (map-get? books book-id) err-not-found))
      (current-owner (unwrap! (map-get? book-ownership book-id) err-not-found))
    )
    (asserts! (is-eq sender current-owner) err-unauthorized)
    (map-set books book-id
      (merge book-data { for-sale: for-sale })
    )
    (ok true)
  )
)

(define-public (update-book-metadata 
  (book-id uint)
  (description (string-utf8 1000))
  (cover-uri (string-utf8 256))
)
  (let
    (
      (sender tx-sender)
      (book-data (unwrap! (map-get? books book-id) err-not-found))
    )
    (asserts! (is-eq sender (get author book-data)) err-unauthorized)
    (map-set books book-id
      (merge book-data { 
        description: description,
        cover-uri: cover-uri
      })
    )
    (ok true)
  )
)

(define-public (update-author-bio (new-bio (string-utf8 500)))
  (let
    (
      (sender tx-sender)
      (author-data (unwrap! (map-get? authors sender) err-not-author))
    )
    (map-set authors sender
      (merge author-data { bio: new-bio })
    )
    (ok true)
  )
)

(define-public (withdraw-platform-earnings (amount uint))
  (let
    (
      (sender tx-sender)
      (available (var-get platform-earnings))
    )
    (asserts! (is-eq sender contract-owner) err-owner-only)
    (asserts! (<= amount available) err-insufficient-funds)
    (unwrap! (as-contract (stx-transfer? amount tx-sender sender)) err-transfer-failed)
    (var-set platform-earnings (- available amount))
    (ok true)
  )
)

;; title: book-publishing
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

