;; BitFi wSTX Collateral Contract
;; Wrapped Stacked STX as collateral for money market

;; Error constants matching BitFi patterns
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INSUFFICIENT-BALANCE (err u201))
(define-constant ERR-INVALID-AMOUNT (err u202))
(define-constant ERR-COLLATERAL-NOT-FOUND (err u203))

;; Precision constant for consistency
(define-constant PRECISION u1000000)

;; Contract owner variable
(define-data-var contract-owner principal tx-sender)

;; Removed invalid principal literal - collateral balance tracking only
;; User collateral balances per asset
(define-map user-collateral
  { user: principal, asset: principal }
  {
    balance: uint,
    last-update-block: uint
  }
)

;; Get user collateral balance for specific asset
(define-read-only (get-user-collateral (user principal) (asset principal))
  (match (map-get? user-collateral { user: user, asset: asset })
    collateral
    (get balance collateral)
    u0
  )
)

;; Deposit wSTX as collateral
(define-public (deposit-collateral (asset principal) (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (let ((current-balance (get-user-collateral tx-sender asset)))
      (map-set user-collateral
        { user: tx-sender, asset: asset }
        {
          balance: (+ current-balance amount),
          last-update-block: stacks-block-height
        }
      )
      
      (ok amount)
    )
  )
)

;; Withdraw collateral
(define-public (withdraw-collateral (asset principal) (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (let ((current-balance (get-user-collateral tx-sender asset)))
      (asserts! (>= current-balance amount) ERR-INSUFFICIENT-BALANCE)
      
      (map-set user-collateral
        { user: tx-sender, asset: asset }
        {
          balance: (- current-balance amount),
          last-update-block: stacks-block-height
        }
      )
      
      (ok amount)
    )
  )
)

;; Liquidate collateral (called by money market)
(define-public (liquidate-collateral (user principal) (asset principal) (amount uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (let ((current-balance (get-user-collateral user asset)))
      (asserts! (>= current-balance amount) ERR-INSUFFICIENT-BALANCE)
      
      (map-set user-collateral
        { user: user, asset: asset }
        {
          balance: (- current-balance amount),
          last-update-block: stacks-block-height
        }
      )
      
      (ok amount)
    )
  )
)

;; Set contract owner
(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (var-set contract-owner new-owner)
    (ok new-owner)
  )
)
