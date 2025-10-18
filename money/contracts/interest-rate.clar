;; BitFi Interest Rate Model
;; Deterministic utilization-based interest accrual with index tracking

(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-MARKET (err u101))
(define-constant ERR-INVALID-PARAMS (err u102))

(define-constant PRECISION u1000000)
(define-constant BLOCKS-PER-YEAR u144) ;; ~10 min blocks, ~525600 blocks per year

;; Configuration
(define-data-var contract-owner principal tx-sender)

;; Interest rate models per market
(define-map interest-models
    principal
    {
        base-rate: uint,
        slope-rate: uint,
        updated-at: uint,
        supply-index: uint,
        borrow-index: uint
    }
)

;; User index snapshots for interest accrual
(define-map user-snapshots
    { user: principal, asset: principal }
    {
        supply-index: uint,
        borrow-index: uint
    }
)

;; Read-only functions

(define-read-only (get-interest-model (asset principal))
    (map-get? interest-models asset)
)

(define-read-only (get-user-snapshot (user principal) (asset principal))
    (map-get? user-snapshots { user: user, asset: asset })
)

(define-read-only (calculate-utilization (total-supply uint) (total-borrowed uint))
    (if (is-eq total-supply u0)
        u0
        (/ (* total-borrowed PRECISION) total-supply)
    )
)

(define-read-only (calculate-borrow-rate (utilization uint) (base-rate uint) (slope-rate uint))
    (+ base-rate (/ (* utilization slope-rate) PRECISION))
)

(define-read-only (calculate-supply-rate (borrow-rate uint) (utilization uint) (reserve-factor uint))
    (/ (* borrow-rate utilization (- PRECISION reserve-factor)) PRECISION)
)

(define-read-only (calculate-index-growth (current-index uint) (rate uint) (blocks-elapsed uint))
    (let (
        (rate-per-block (/ rate BLOCKS-PER-YEAR))
        (index-growth (/ (* current-index rate-per-block blocks-elapsed) PRECISION))
    )
        (+ current-index index-growth)
    )
)

(define-read-only (accrue-supply-interest (user-balance uint) (current-supply-index uint) (user-supply-index uint))
    (if (is-eq user-supply-index u0)
        user-balance
        (/ (* user-balance current-supply-index) user-supply-index)
    )
)

(define-read-only (accrue-borrow-interest (user-balance uint) (current-borrow-index uint) (user-borrow-index uint))
    (if (is-eq user-borrow-index u0)
        user-balance
        (/ (* user-balance current-borrow-index) user-borrow-index)
    )
)

;; Public functions

(define-public (initialize-rate-model (asset principal) (base-rate uint) (slope-rate uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (asserts! (and (> base-rate u0) (> slope-rate u0)) ERR-INVALID-PARAMS)
        
        (map-set interest-models asset {
            base-rate: base-rate,
            slope-rate: slope-rate,
            updated-at: stacks-block-height,
            supply-index: PRECISION,
            borrow-index: PRECISION
        })
        
        (ok asset)
    )
)

(define-public (update-rate-model (asset principal) (base-rate uint) (slope-rate uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (asserts! (and (> base-rate u0) (> slope-rate u0)) ERR-INVALID-PARAMS)
        
        (match (map-get? interest-models asset)
            model
            (begin
                (map-set interest-models asset (merge model {
                    base-rate: base-rate,
                    slope-rate: slope-rate
                }))
                (ok true)
            )
            ERR-INVALID-MARKET
        )
    )
)

(define-public (accrue-interest (asset principal) (total-supply uint) (total-borrowed uint) (reserve-factor uint))
    (match (map-get? interest-models asset)
        model
        (let (
            (blocks-elapsed (- stacks-block-height (get updated-at model)))
            (utilization (calculate-utilization total-supply total-borrowed))
            (borrow-rate (calculate-borrow-rate utilization (get base-rate model) (get slope-rate model)))
            (supply-rate (calculate-supply-rate borrow-rate utilization reserve-factor))
            (new-borrow-index (calculate-index-growth (get borrow-index model) borrow-rate blocks-elapsed))
            (new-supply-index (calculate-index-growth (get supply-index model) supply-rate blocks-elapsed))
        )
            (map-set interest-models asset {
                base-rate: (get base-rate model),
                slope-rate: (get slope-rate model),
                updated-at: stacks-block-height,
                supply-index: new-supply-index,
                borrow-index: new-borrow-index
            })
            
            (ok {
                borrow-index: new-borrow-index,
                supply-index: new-supply-index,
                utilization: utilization,
                borrow-rate: borrow-rate
            })
        )
        ERR-INVALID-MARKET
    )
)

(define-public (snapshot-user-indices (user principal) (asset principal) (supply-index uint) (borrow-index uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        
        (map-set user-snapshots { user: user, asset: asset } {
            supply-index: supply-index,
            borrow-index: borrow-index
        })
        
        (ok true)
    )
)

(define-public (transfer-ownership (new-owner principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (var-set contract-owner new-owner)
        (ok new-owner)
    )
)