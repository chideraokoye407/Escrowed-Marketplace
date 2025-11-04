(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-timeout-not-reached (err u107))
(define-constant err-offer-exists (err u108))
(define-constant err-offer-too-low (err u109))

(define-constant dispute-timeout-blocks u144)
(define-constant platform-fee-percentage u250)
(define-constant fee-basis-points u10000)
(define-constant default-listing-duration u1008)

(define-data-var fee-collector principal contract-owner)
(define-data-var collected-fees uint u0)

(define-data-var next-listing-id uint u1)
(define-data-var next-offer-id uint u1)

(define-map approved-sellers
  { seller: principal }
  { approved: bool }
)

(define-read-only (is-approved-seller (p principal))
  (match (map-get? approved-sellers { seller: p })
    entry (get approved entry)
    false
  )
)

(define-map listings
  { listing-id: uint }
  {
    seller: principal,
    buyer: (optional principal),
    title: (string-ascii 100),
    description: (string-ascii 500),
    price: uint,
    status: (string-ascii 20),
    created-at: uint,
    escrow-released: bool,
    purchased-at: (optional uint),
    expires-at: uint
  }
)

(define-map escrow-funds
  { listing-id: uint }
  { amount: uint, deposited-by: principal }
)

(define-map offers
  { offer-id: uint }
  {
    listing-id: uint,
    buyer: principal,
    offer-amount: uint,
    status: (string-ascii 20),
    created-at: uint
  }
)

(define-map listing-offers
  { listing-id: uint, buyer: principal }
  { offer-id: uint }
)

(define-public (create-listing (title (string-ascii 100)) (description (string-ascii 500)) (price uint))
  (let ((listing-id (var-get next-listing-id)))
    (asserts! (> price u0) err-invalid-amount)
    (asserts! (is-approved-seller tx-sender) err-unauthorized)
    (map-set listings
      { listing-id: listing-id }
      {
        seller: tx-sender,
        buyer: none,
        title: title,
        description: description,
        price: price,
        status: "active",
        created-at: stacks-block-height,
        escrow-released: false,
        purchased-at: none,
        expires-at: (+ stacks-block-height default-listing-duration)
      }
    )
    (var-set next-listing-id (+ listing-id u1))
    (ok listing-id)
  )
)

(define-public (approve-seller (p principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set approved-sellers { seller: p } { approved: true })
    (ok true)
  )
)

(define-public (revoke-seller (p principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-delete approved-sellers { seller: p })
    (ok true)
  )
)

(define-public (purchase-item (listing-id uint))
  (let ((listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found)))
    (asserts! (is-eq (get status listing) "active") err-invalid-status)
    (asserts! (is-none (get buyer listing)) err-already-exists)
    (asserts! (not (is-eq tx-sender (get seller listing))) err-unauthorized)
    (asserts! (< stacks-block-height (get expires-at listing)) err-invalid-status)
    (try! (stx-transfer? (get price listing) tx-sender (as-contract tx-sender)))
    (map-set listings
      { listing-id: listing-id }
      (merge listing {
        buyer: (some tx-sender),
        status: "purchased",
        purchased-at: (some stacks-block-height)
      })
    )
    (map-set escrow-funds
      { listing-id: listing-id }
      { amount: (get price listing), deposited-by: tx-sender }
    )
    (ok true)
  )
)

(define-public (confirm-delivery (listing-id uint))
  (let (
    (listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found))
    (escrow (unwrap! (map-get? escrow-funds { listing-id: listing-id }) err-not-found))
  )
    (asserts! (is-eq (get status listing) "purchased") err-invalid-status)
    (asserts! (is-eq (some tx-sender) (get buyer listing)) err-unauthorized)
    (asserts! (not (get escrow-released listing)) err-invalid-status)
    (let (
      (fee-amount (/ (* (get amount escrow) platform-fee-percentage) fee-basis-points))
      (seller-amount (- (get amount escrow) fee-amount))
    )
      (try! (as-contract (stx-transfer? seller-amount tx-sender (get seller listing))))
      (try! (as-contract (stx-transfer? fee-amount tx-sender (var-get fee-collector))))
      (var-set collected-fees (+ (var-get collected-fees) fee-amount))
    )
    (map-set listings
      { listing-id: listing-id }
      (merge listing {
        status: "completed",
        escrow-released: true
      })
    )
    (map-delete escrow-funds { listing-id: listing-id })
    (ok true)
  )
)

(define-public (cancel-purchase (listing-id uint))
  (let (
    (listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found))
    (escrow (unwrap! (map-get? escrow-funds { listing-id: listing-id }) err-not-found))
  )
    (asserts! (is-eq (get status listing) "purchased") err-invalid-status)
    (asserts! (is-eq (some tx-sender) (get buyer listing)) err-unauthorized)
    (asserts! (not (get escrow-released listing)) err-invalid-status)
    (try! (as-contract (stx-transfer? (get amount escrow) tx-sender tx-sender)))
    (map-set listings
      { listing-id: listing-id }
      (merge listing {
        buyer: none,
        status: "active",
        escrow-released: false,
        purchased-at: none
      })
    )
    (map-delete escrow-funds { listing-id: listing-id })
    (ok true)
  )
)

(define-public (dispute-resolution (listing-id uint) (refund-buyer bool))
  (let (
    (listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found))
    (escrow (unwrap! (map-get? escrow-funds { listing-id: listing-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status listing) "purchased") err-invalid-status)
    (asserts! (not (get escrow-released listing)) err-invalid-status)
    (let (
      (fee-amount (/ (* (get amount escrow) platform-fee-percentage) fee-basis-points))
      (refund-amount (- (get amount escrow) fee-amount))
    )
      (if refund-buyer
        (try! (as-contract (stx-transfer? refund-amount tx-sender (unwrap! (get buyer listing) err-not-found))))
        (try! (as-contract (stx-transfer? refund-amount tx-sender (get seller listing))))
      )
      (try! (as-contract (stx-transfer? fee-amount tx-sender (var-get fee-collector))))
      (var-set collected-fees (+ (var-get collected-fees) fee-amount))
    )
    (map-set listings
      { listing-id: listing-id }
      (merge listing {
        status: (if refund-buyer "refunded" "completed"),
        escrow-released: true
      })
    )
    (map-delete escrow-funds { listing-id: listing-id })
    (ok true)
  )
)

(define-public (remove-listing (listing-id uint))
  (let ((listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get seller listing)) err-unauthorized)
    (asserts! (is-eq (get status listing) "active") err-invalid-status)
    (map-set listings
      { listing-id: listing-id }
      (merge listing { status: "removed" })
    )
    (ok true)
  )
)

(define-read-only (get-listing (listing-id uint))
  (map-get? listings { listing-id: listing-id })
)

(define-read-only (get-escrow-info (listing-id uint))
  (map-get? escrow-funds { listing-id: listing-id })
)

(define-read-only (get-next-listing-id)
  (var-get next-listing-id)
)

(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

(define-read-only (is-listing-owner (listing-id uint) (user principal))
  (match (map-get? listings { listing-id: listing-id })
    listing (is-eq user (get seller listing))
    false
  )
)

(define-read-only (is-listing-buyer (listing-id uint) (user principal))
  (match (map-get? listings { listing-id: listing-id })
    listing (is-eq (some user) (get buyer listing))
    false
  )
)

(define-read-only (get-listing-status (listing-id uint))
  (match (map-get? listings { listing-id: listing-id })
    listing (some (get status listing))
    none
  )
)

(define-read-only (can-confirm-delivery (listing-id uint) (user principal))
  (match (map-get? listings { listing-id: listing-id })
    listing (and 
      (is-eq (get status listing) "purchased")
      (is-eq (some user) (get buyer listing))
      (not (get escrow-released listing))
    )
    false
  )
)

(define-read-only (can-cancel-purchase (listing-id uint) (user principal))
  (match (map-get? listings { listing-id: listing-id })
    listing (and 
      (is-eq (get status listing) "purchased")
      (is-eq (some user) (get buyer listing))
      (not (get escrow-released listing))
    )
    false
  )
)

(define-public (auto-release-escrow (listing-id uint))
  (let (
    (listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found))
    (escrow (unwrap! (map-get? escrow-funds { listing-id: listing-id }) err-not-found))
    (purchased-block (unwrap! (get purchased-at listing) err-invalid-status))
    (timeout-block (+ purchased-block dispute-timeout-blocks))
  )
    (asserts! (is-eq (get status listing) "purchased") err-invalid-status)
    (asserts! (not (get escrow-released listing)) err-invalid-status)
    (asserts! (>= stacks-block-height timeout-block) err-timeout-not-reached)
    (let (
      (fee-amount (/ (* (get amount escrow) platform-fee-percentage) fee-basis-points))
      (seller-amount (- (get amount escrow) fee-amount))
    )
      (try! (as-contract (stx-transfer? seller-amount tx-sender (get seller listing))))
      (try! (as-contract (stx-transfer? fee-amount tx-sender (var-get fee-collector))))
      (var-set collected-fees (+ (var-get collected-fees) fee-amount))
    )
    (map-set listings
      { listing-id: listing-id }
      (merge listing {
        status: "completed",
        escrow-released: true
      })
    )
    (map-delete escrow-funds { listing-id: listing-id })
    (ok true)
  )
)

(define-read-only (is-timeout-reached (listing-id uint))
  (match (map-get? listings { listing-id: listing-id })
    listing (match (get purchased-at listing)
      purchased-block (>= stacks-block-height (+ purchased-block dispute-timeout-blocks))
      false
    )
    false
  )
)

(define-public (set-fee-collector (new-collector principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set fee-collector new-collector)
    (ok true)
  )
)

(define-public (withdraw-fees)
  (let ((fee-balance (var-get collected-fees)))
    (asserts! (is-eq tx-sender (var-get fee-collector)) err-unauthorized)
    (asserts! (> fee-balance u0) err-invalid-amount)
    (try! (stx-transfer? fee-balance (as-contract tx-sender) (var-get fee-collector)))
    (var-set collected-fees u0)
    (ok fee-balance)
  )
)

(define-read-only (get-platform-fee-percentage)
  platform-fee-percentage
)

(define-read-only (get-fee-collector)
  (var-get fee-collector)
)

(define-read-only (get-collected-fees)
  (var-get collected-fees)
)

(define-read-only (calculate-fee (amount uint))
  (/ (* amount platform-fee-percentage) fee-basis-points)
)

(define-read-only (calculate-net-amount (amount uint))
  (- amount (calculate-fee amount))
)

(define-public (extend-listing (listing-id uint) (additional-blocks uint))
  (let ((listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get seller listing)) err-unauthorized)
    (asserts! (is-eq (get status listing) "active") err-invalid-status)
    (map-set listings
      { listing-id: listing-id }
      (merge listing {
        expires-at: (+ (get expires-at listing) additional-blocks)
      })
    )
    (ok true)
  )
)

(define-public (mark-expired (listing-id uint))
  (let ((listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found)))
    (asserts! (is-eq (get status listing) "active") err-invalid-status)
    (asserts! (>= stacks-block-height (get expires-at listing)) err-invalid-status)
    (map-set listings
      { listing-id: listing-id }
      (merge listing { status: "expired" })
    )
    (ok true)
  )
)

(define-public (renew-listing (listing-id uint))
  (let ((listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get seller listing)) err-unauthorized)
    (asserts! (or (is-eq (get status listing) "expired") (is-eq (get status listing) "active")) err-invalid-status)
    (map-set listings
      { listing-id: listing-id }
      (merge listing {
        status: "active",
        expires-at: (+ stacks-block-height default-listing-duration)
      })
    )
    (ok true)
  )
)

(define-read-only (is-listing-expired (listing-id uint))
  (match (map-get? listings { listing-id: listing-id })
    listing (>= stacks-block-height (get expires-at listing))
    false
  )
)

(define-read-only (get-listing-expiration (listing-id uint))
  (match (map-get? listings { listing-id: listing-id })
    listing (some (get expires-at listing))
    none
  )
)

(define-read-only (blocks-until-expiry (listing-id uint))
  (match (map-get? listings { listing-id: listing-id })
    listing (if (> (get expires-at listing) stacks-block-height)
              (some (- (get expires-at listing) stacks-block-height))
              (some u0)
            )
    none
  )
)

(define-public (make-offer (listing-id uint) (offer-amount uint))
  (let (
    (listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found))
    (offer-id (var-get next-offer-id))
    (existing-offer (map-get? listing-offers { listing-id: listing-id, buyer: tx-sender }))
  )
    (asserts! (is-eq (get status listing) "active") err-invalid-status)
    (asserts! (< stacks-block-height (get expires-at listing)) err-invalid-status)
    (asserts! (not (is-eq tx-sender (get seller listing))) err-unauthorized)
    (asserts! (> offer-amount u0) err-invalid-amount)
    (asserts! (is-none existing-offer) err-offer-exists)
    (map-set offers
      { offer-id: offer-id }
      {
        listing-id: listing-id,
        buyer: tx-sender,
        offer-amount: offer-amount,
        status: "pending",
        created-at: stacks-block-height
      }
    )
    (map-set listing-offers
      { listing-id: listing-id, buyer: tx-sender }
      { offer-id: offer-id }
    )
    (var-set next-offer-id (+ offer-id u1))
    (ok offer-id)
  )
)

(define-public (accept-offer (offer-id uint))
  (let (
    (offer (unwrap! (map-get? offers { offer-id: offer-id }) err-not-found))
    (listing (unwrap! (map-get? listings { listing-id: (get listing-id offer) }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get seller listing)) err-unauthorized)
    (asserts! (is-eq (get status listing) "active") err-invalid-status)
    (asserts! (is-eq (get status offer) "pending") err-invalid-status)
    (asserts! (< stacks-block-height (get expires-at listing)) err-invalid-status)
    (try! (stx-transfer? (get offer-amount offer) (get buyer offer) (as-contract tx-sender)))
    (map-set listings
      { listing-id: (get listing-id offer) }
      (merge listing {
        buyer: (some (get buyer offer)),
        status: "purchased",
        purchased-at: (some stacks-block-height),
        price: (get offer-amount offer)
      })
    )
    (map-set escrow-funds
      { listing-id: (get listing-id offer) }
      { amount: (get offer-amount offer), deposited-by: (get buyer offer) }
    )
    (map-set offers
      { offer-id: offer-id }
      (merge offer { status: "accepted" })
    )
    (ok true)
  )
)

(define-public (reject-offer (offer-id uint))
  (let (
    (offer (unwrap! (map-get? offers { offer-id: offer-id }) err-not-found))
    (listing (unwrap! (map-get? listings { listing-id: (get listing-id offer) }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get seller listing)) err-unauthorized)
    (asserts! (is-eq (get status offer) "pending") err-invalid-status)
    (map-set offers
      { offer-id: offer-id }
      (merge offer { status: "rejected" })
    )
    (ok true)
  )
)

(define-public (cancel-offer (offer-id uint))
  (let ((offer (unwrap! (map-get? offers { offer-id: offer-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get buyer offer)) err-unauthorized)
    (asserts! (is-eq (get status offer) "pending") err-invalid-status)
    (map-set offers
      { offer-id: offer-id }
      (merge offer { status: "cancelled" })
    )
    (ok true)
  )
)

(define-read-only (get-offer (offer-id uint))
  (map-get? offers { offer-id: offer-id })
)

(define-read-only (get-buyer-offer-for-listing (listing-id uint) (buyer principal))
  (match (map-get? listing-offers { listing-id: listing-id, buyer: buyer })
    entry (map-get? offers { offer-id: (get offer-id entry) })
    none
  )
)

(define-read-only (has-pending-offer (listing-id uint) (buyer principal))
  (match (get-buyer-offer-for-listing listing-id buyer)
    offer (is-eq (get status offer) "pending")
    false
  )
)
