(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-timeout-not-reached (err u107))

(define-constant dispute-timeout-blocks u144)

(define-data-var next-listing-id uint u1)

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
    purchased-at: (optional uint)
  }
)

(define-map escrow-funds
  { listing-id: uint }
  { amount: uint, deposited-by: principal }
)

(define-public (create-listing (title (string-ascii 100)) (description (string-ascii 500)) (price uint))
  (let ((listing-id (var-get next-listing-id)))
    (asserts! (> price u0) err-invalid-amount)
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
        purchased-at: none
      }
    )
    (var-set next-listing-id (+ listing-id u1))
    (ok listing-id)
  )
)

(define-public (purchase-item (listing-id uint))
  (let ((listing (unwrap! (map-get? listings { listing-id: listing-id }) err-not-found)))
    (asserts! (is-eq (get status listing) "active") err-invalid-status)
    (asserts! (is-none (get buyer listing)) err-already-exists)
    (asserts! (not (is-eq tx-sender (get seller listing))) err-unauthorized)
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
    (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (get seller listing))))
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
    (if refund-buyer
      (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (unwrap! (get buyer listing) err-not-found))))
      (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (get seller listing))))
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
    (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (get seller listing))))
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