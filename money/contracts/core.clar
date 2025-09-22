;; BitFi Core Money Market Contract
;; Decentralized Bitcoin Lending Protocol - MVP Implementation
;; Compatible with Clarinet 3.6.1 and Clarity 3.0

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_MARKET_NOT_FOUND (err u104))
(define-constant ERR_USER_NOT_FOUND (err u105))
(define-constant ERR_LIQUIDATION_NOT_ALLOWED (err u106))

;; Precision constants for calculations
(define-constant PRECISION u1000000) ;; 6 decimal places
(define-constant SECONDS_PER_YEAR u31536000) ;; 365 * 24 * 60 * 60

;; Data Variables
(define-data-var contract-owner principal CONTRACT_OWNER)

;; Data Maps

;; Market data for each asset
(define-map markets
  { asset: principal }
  {
    total-supply: uint,
    total-borrowed: uint,
    supply-index: uint,
    borrow-index: uint,
    last-update-block: uint,
    base-rate: uint,
    slope-rate: uint,
    collateral-factor: uint,
    liquidation-threshold: uint,
    liquidation-bonus: uint,
    reserve-factor: uint,
    is-active: bool
  }
)

;; User positions for each market
(define-map user-positions
  { user: principal, asset: principal }
  {
    supply-balance: uint,
    borrow-balance: uint,
    supply-index-snapshot: uint,
    borrow-index-snapshot: uint,
    last-update-block: uint
  }
)

;; User collateral tracking
(define-map user-collateral
  { user: principal }
  {
    total-collateral-value: uint,
    total-borrow-value: uint,
    health-factor: uint,
    last-update-block: uint
  }
)

;; Helper Functions

;; Calculate utilization rate: totalBorrow / totalSupply
(define-private (calculate-utilization (total-supply uint) (total-borrowed uint))
  (if (is-eq total-supply u0)
    u0
    (/ (* total-borrowed PRECISION) total-supply)
  )
)

;; Calculate interest rate based on utilization
(define-private (calculate-interest-rate (utilization uint) (base-rate uint) (slope-rate uint))
  (+ base-rate (/ (* utilization slope-rate) PRECISION))
)

;; Calculate compound interest index
(define-private (calculate-new-index (current-index uint) (rate uint) (blocks-elapsed uint))
  (let ((rate-per-block (/ rate (* SECONDS_PER_YEAR u144)))) ;; Assuming ~10 min blocks
    (+ current-index (/ (* current-index rate-per-block blocks-elapsed) PRECISION))
  )
)

;; Update market indices
(define-private (update-market-indices (asset principal))
  (let (
    (market-data (unwrap! (map-get? markets { asset: asset }) ERR_MARKET_NOT_FOUND))
    (blocks-elapsed (- stacks-block-height (get last-update-block market-data)))
    (utilization (calculate-utilization (get total-supply market-data) (get total-borrowed market-data)))
    (interest-rate (calculate-interest-rate utilization (get base-rate market-data) (get slope-rate market-data)))
    (new-supply-index (calculate-new-index (get supply-index market-data) interest-rate blocks-elapsed))
    (new-borrow-index (calculate-new-index (get borrow-index market-data) interest-rate blocks-elapsed))
  )
    (map-set markets
      { asset: asset }
      (merge market-data {
        supply-index: new-supply-index,
        borrow-index: new-borrow-index,
        last-update-block: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Calculate user's actual balance with accrued interest
(define-private (calculate-user-supply-balance (user principal) (asset principal))
  (match (map-get? user-positions { user: user, asset: asset })
    user-pos
    (match (map-get? markets { asset: asset })
      market-data
      (let (
        (user-balance (get supply-balance user-pos))
        (user-index (get supply-index-snapshot user-pos))
        (current-index (get supply-index market-data))
      )
        (if (is-eq user-index u0)
          user-balance
          (/ (* user-balance current-index) user-index)
        )
      )
      u0
    )
    u0
  )
)

(define-private (calculate-user-borrow-balance (user principal) (asset principal))
  (match (map-get? user-positions { user: user, asset: asset })
    user-pos
    (match (map-get? markets { asset: asset })
      market-data
      (let (
        (user-balance (get borrow-balance user-pos))
        (user-index (get borrow-index-snapshot user-pos))
        (current-index (get borrow-index market-data))
      )
        (if (is-eq user-index u0)
          user-balance
          (/ (* user-balance current-index) user-index)
        )
      )
      u0
    )
    u0
  )
)

;; Admin Functions

;; Initialize a new market
(define-public (initialize-market 
  (asset principal)
  (base-rate uint)
  (slope-rate uint)
  (collateral-factor uint)
  (liquidation-threshold uint)
  (liquidation-bonus uint)
  (reserve-factor uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (map-set markets
      { asset: asset }
      {
        total-supply: u0,
        total-borrowed: u0,
        supply-index: PRECISION,
        borrow-index: PRECISION,
        last-update-block: stacks-block-height,
        base-rate: base-rate,
        slope-rate: slope-rate,
        collateral-factor: collateral-factor,
        liquidation-threshold: liquidation-threshold,
        liquidation-bonus: liquidation-bonus,
        reserve-factor: reserve-factor,
        is-active: true
      }
    )
    (ok true)
  )
)

;; Core Lending Functions

;; Supply/Deposit function
(define-public (supply (asset principal) (amount uint))
  (let (
    (market-data (unwrap! (map-get? markets { asset: asset }) ERR_MARKET_NOT_FOUND))
    (current-user-pos (default-to 
      { supply-balance: u0, borrow-balance: u0, supply-index-snapshot: PRECISION, borrow-index-snapshot: PRECISION, last-update-block: stacks-block-height }
      (map-get? user-positions { user: tx-sender, asset: asset })
    ))
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (get is-active market-data) ERR_MARKET_NOT_FOUND)
    
    ;; Update market indices
    (try! (update-market-indices asset))
    
    ;; Calculate user's current supply balance with interest
    (let (
      (updated-market (unwrap! (map-get? markets { asset: asset }) ERR_MARKET_NOT_FOUND))
      (current-supply-balance (calculate-user-supply-balance tx-sender asset))
      (new-supply-balance (+ current-supply-balance amount))
      (new-total-supply (+ (get total-supply updated-market) amount))
    )
      ;; Update user position
      (map-set user-positions
        { user: tx-sender, asset: asset }
        (merge current-user-pos {
          supply-balance: new-supply-balance,
          supply-index-snapshot: (get supply-index updated-market),
          last-update-block: stacks-block-height
        })
      )
      
      ;; Update market totals
      (map-set markets
        { asset: asset }
        (merge updated-market { total-supply: new-total-supply })
      )
      
      ;; Transfer tokens to contract (simplified - in real implementation would use SIP-010)
      (ok true)
    )
  )
)

;; Withdraw function
(define-public (withdraw (asset principal) (amount uint))
  (let (
    (market-data (unwrap! (map-get? markets { asset: asset }) ERR_MARKET_NOT_FOUND))
    (user-pos (unwrap! (map-get? user-positions { user: tx-sender, asset: asset }) ERR_USER_NOT_FOUND))
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (get is-active market-data) ERR_MARKET_NOT_FOUND)
    
    ;; Update market indices
    (try! (update-market-indices asset))
    
    (let (
      (updated-market (unwrap! (map-get? markets { asset: asset }) ERR_MARKET_NOT_FOUND))
      (current-supply-balance (calculate-user-supply-balance tx-sender asset))
      (available-liquidity (- (get total-supply updated-market) (get total-borrowed updated-market)))
    )
      (asserts! (>= current-supply-balance amount) ERR_INSUFFICIENT_BALANCE)
      (asserts! (>= available-liquidity amount) ERR_INSUFFICIENT_BALANCE)
      
      (let (
        (new-supply-balance (- current-supply-balance amount))
        (new-total-supply (- (get total-supply updated-market) amount))
      )
        ;; Update user position
        (map-set user-positions
          { user: tx-sender, asset: asset }
          (merge user-pos {
            supply-balance: new-supply-balance,
            supply-index-snapshot: (get supply-index updated-market),
            last-update-block: stacks-block-height
          })
        )
        
        ;; Update market totals
        (map-set markets
          { asset: asset }
          (merge updated-market { total-supply: new-total-supply })
        )
        
        (ok true)
      )
    )
  )
)

;; Borrow function
(define-public (borrow (asset principal) (amount uint))
  (let (
    (market-data (unwrap! (map-get? markets { asset: asset }) ERR_MARKET_NOT_FOUND))
    (current-user-pos (default-to 
      { supply-balance: u0, borrow-balance: u0, supply-index-snapshot: PRECISION, borrow-index-snapshot: PRECISION, last-update-block: stacks-block-height }
      (map-get? user-positions { user: tx-sender, asset: asset })
    ))
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (get is-active market-data) ERR_MARKET_NOT_FOUND)
    
    ;; Update market indices
    (try! (update-market-indices asset))
    
    (let (
      (updated-market (unwrap! (map-get? markets { asset: asset }) ERR_MARKET_NOT_FOUND))
      (available-liquidity (- (get total-supply updated-market) (get total-borrowed updated-market)))
      (current-borrow-balance (calculate-user-borrow-balance tx-sender asset))
      (new-borrow-balance (+ current-borrow-balance amount))
      (new-total-borrowed (+ (get total-borrowed updated-market) amount))
    )
      (asserts! (>= available-liquidity amount) ERR_INSUFFICIENT_BALANCE)
      ;; TODO: Add collateral check here
      
      ;; Update user position
      (map-set user-positions
        { user: tx-sender, asset: asset }
        (merge current-user-pos {
          borrow-balance: new-borrow-balance,
          borrow-index-snapshot: (get borrow-index updated-market),
          last-update-block: stacks-block-height
        })
      )
      
      ;; Update market totals
      (map-set markets
        { asset: asset }
        (merge updated-market { total-borrowed: new-total-borrowed })
      )
      
      (ok true)
    )
  )
)

;; Repay function
(define-public (repay (asset principal) (amount uint))
  (let (
    (market-data (unwrap! (map-get? markets { asset: asset }) ERR_MARKET_NOT_FOUND))
    (user-pos (unwrap! (map-get? user-positions { user: tx-sender, asset: asset }) ERR_USER_NOT_FOUND))
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (get is-active market-data) ERR_MARKET_NOT_FOUND)
    
    ;; Update market indices
    (try! (update-market-indices asset))
    
    (let (
      (updated-market (unwrap! (map-get? markets { asset: asset }) ERR_MARKET_NOT_FOUND))
      (current-borrow-balance (calculate-user-borrow-balance tx-sender asset))
      (repay-amount (if (> amount current-borrow-balance) current-borrow-balance amount))
      (new-borrow-balance (- current-borrow-balance repay-amount))
      (new-total-borrowed (- (get total-borrowed updated-market) repay-amount))
    )
      ;; Update user position
      (map-set user-positions
        { user: tx-sender, asset: asset }
        (merge user-pos {
          borrow-balance: new-borrow-balance,
          borrow-index-snapshot: (get borrow-index updated-market),
          last-update-block: stacks-block-height
        })
      )
      
      ;; Update market totals
      (map-set markets
        { asset: asset }
        (merge updated-market { total-borrowed: new-total-borrowed })
      )
      
      (ok repay-amount)
    )
  )
)

;; Read-only functions

;; Get market information
(define-read-only (get-market-info (asset principal))
  (map-get? markets { asset: asset })
)

;; Get user position
(define-read-only (get-user-position (user principal) (asset principal))
  (map-get? user-positions { user: user, asset: asset })
)

;; Get user's current supply balance with accrued interest
(define-read-only (get-user-supply-balance (user principal) (asset principal))
  (calculate-user-supply-balance user asset)
)

;; Get user's current borrow balance with accrued interest
(define-read-only (get-user-borrow-balance (user principal) (asset principal))
  (calculate-user-borrow-balance user asset)
)

;; Get current utilization rate for a market
(define-read-only (get-utilization-rate (asset principal))
  (match (map-get? markets { asset: asset })
    market-data
    (ok (calculate-utilization (get total-supply market-data) (get total-borrowed market-data)))
    ERR_MARKET_NOT_FOUND
  )
)

;; Get current interest rate for a market
(define-read-only (get-interest-rate (asset principal))
  (match (map-get? markets { asset: asset })
    market-data
    (let ((utilization (calculate-utilization (get total-supply market-data) (get total-borrowed market-data))))
      (ok (calculate-interest-rate utilization (get base-rate market-data) (get slope-rate market-data)))
    )
    ERR_MARKET_NOT_FOUND
  )
)
