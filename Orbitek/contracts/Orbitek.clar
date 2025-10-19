;; Orbitek - Interstellar Mining and Resource Extraction Protocol
;; A decentralized space mining protocol for extracting cosmic resources on Stacks blockchain

;; Error codes
(define-constant err-commander-only (err u300))
(define-constant err-not-authorized (err u301))
(define-constant err-insufficient-fuel (err u302))
(define-constant err-invalid-fuel (err u303))
(define-constant err-asteroid-not-found (err u304))
(define-constant err-already-mining (err u305))
(define-constant err-not-mining (err u306))
(define-constant err-invalid-asteroid (err u307))
(define-constant err-station-offline (err u308))
(define-constant err-invalid-orbit (err u309))
(define-constant err-extraction-incomplete (err u310))

;; Space station commander
(define-data-var station-commander principal tx-sender)
(define-data-var station-operational bool false)

;; Asteroid configuration
(define-map asteroid-belts
  { asteroid-id: uint }
  {
    mineral-type: (string-ascii 32),
    extraction-yield: uint,
    min-fuel-cost: uint,
    orbit-duration: uint,
    total-extracted: uint,
    minable: bool
  }
)

;; Miner operations
(define-map mining-rigs
  { miner: principal, asteroid-id: uint }
  {
    fuel-invested: uint,
    deployment-time: uint,
    last-extraction: uint,
    resources-mined: uint
  }
)

;; Asteroid counter
(define-data-var asteroid-counter uint u0)

;; Total station vault
(define-data-var station-vault uint u0)

;; Resource stockpile
(define-data-var resource-stockpile uint u0)

;; Read-only functions

;; Get station commander
(define-read-only (get-station-commander)
  (var-get station-commander)
)

;; Check if station is offline
(define-read-only (is-station-offline)
  (var-get station-operational)
)

;; Get asteroid information
(define-read-only (get-asteroid-info (asteroid-id uint))
  (map-get? asteroid-belts { asteroid-id: asteroid-id })
)

;; Get miner rig information
(define-read-only (get-mining-rig (miner principal) (asteroid-id uint))
  (map-get? mining-rigs { miner: miner, asteroid-id: asteroid-id })
)

;; Calculate extractable resources
(define-read-only (calculate-extractable-resources (miner principal) (asteroid-id uint))
  (let
    (
      (rig-info (unwrap! (get-mining-rig miner asteroid-id) (err u0)))
      (asteroid-info (unwrap! (get-asteroid-info asteroid-id) (err u0)))
      (current-cycle stacks-block-height)
      (cycle-diff (- current-cycle (get last-extraction rig-info)))
      (fuel-amount (get fuel-invested rig-info))
      (extraction-yield (get extraction-yield asteroid-info))
    )
    (ok (/ (* fuel-amount extraction-yield cycle-diff) u52560)) ;; Annual extraction rate calculation
  )
)

;; Get total asteroids count
(define-read-only (get-total-asteroids)
  (var-get asteroid-counter)
)

;; Get station vault
(define-read-only (get-station-vault)
  (var-get station-vault)
)

;; Get resource stockpile
(define-read-only (get-resource-stockpile)
  (var-get resource-stockpile)
)

;; Private functions

;; Check if caller is station commander
(define-private (is-station-commander (caller principal))
  (is-eq caller (var-get station-commander))
)

;; Update miner extraction
(define-private (update-miner-extraction (miner principal) (asteroid-id uint))
  (let
    (
      (extractable-resources (unwrap! (calculate-extractable-resources miner asteroid-id) (err u0)))
      (rig-info (unwrap! (get-mining-rig miner asteroid-id) (err u0)))
      (current-cycle stacks-block-height)
    )
    (map-set mining-rigs
      { miner: miner, asteroid-id: asteroid-id }
      (merge rig-info {
        last-extraction: current-cycle,
        resources-mined: (+ (get resources-mined rig-info) extractable-resources)
      })
    )
    (ok extractable-resources)
  )
)

;; Public functions

;; Discover a new asteroid belt (commander only)
(define-public (discover-asteroid (mineral-type (string-ascii 32)) (extraction-yield uint) (min-fuel-cost uint) (orbit-duration uint))
  (let
    (
      (new-asteroid-id (+ (var-get asteroid-counter) u1))
    )
    (asserts! (is-station-commander tx-sender) err-commander-only)
    (asserts! (not (var-get station-operational)) err-station-offline)
    (asserts! (> extraction-yield u0) err-invalid-fuel)
    (asserts! (> min-fuel-cost u0) err-invalid-fuel)
    
    (map-set asteroid-belts
      { asteroid-id: new-asteroid-id }
      {
        mineral-type: mineral-type,
        extraction-yield: extraction-yield,
        min-fuel-cost: min-fuel-cost,
        orbit-duration: orbit-duration,
        total-extracted: u0,
        minable: true
      }
    )
    (var-set asteroid-counter new-asteroid-id)
    (ok new-asteroid-id)
  )
)

;; Deploy mining rig to asteroid
(define-public (deploy-rig (asteroid-id uint) (fuel uint))
  (let
    (
      (asteroid-info (unwrap! (get-asteroid-info asteroid-id) err-asteroid-not-found))
      (current-cycle stacks-block-height)
      (existing-rig (map-get? mining-rigs { miner: tx-sender, asteroid-id: asteroid-id }))
    )
    (asserts! (not (var-get station-operational)) err-station-offline)
    (asserts! (get minable asteroid-info) err-invalid-asteroid)
    (asserts! (>= fuel (get min-fuel-cost asteroid-info)) err-invalid-fuel)
    (asserts! (>= (stx-get-balance tx-sender) fuel) err-insufficient-fuel)
    (asserts! (is-none existing-rig) err-already-mining)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? fuel tx-sender (as-contract tx-sender)))
    
    ;; Update station vault
    (var-set station-vault (+ (var-get station-vault) fuel))
    
    ;; Update asteroid total extracted
    (map-set asteroid-belts
      { asteroid-id: asteroid-id }
      (merge asteroid-info { total-extracted: (+ (get total-extracted asteroid-info) fuel) })
    )
    
    ;; Create rig record
    (map-set mining-rigs
      { miner: tx-sender, asteroid-id: asteroid-id }
      {
        fuel-invested: fuel,
        deployment-time: current-cycle,
        last-extraction: current-cycle,
        resources-mined: u0
      }
    )
    
    (ok true)
  )
)

;; Recall mining rig from asteroid
(define-public (recall-rig (asteroid-id uint))
  (let
    (
      (rig-info (unwrap! (get-mining-rig tx-sender asteroid-id) err-not-mining))
      (asteroid-info (unwrap! (get-asteroid-info asteroid-id) err-asteroid-not-found))
      (current-cycle stacks-block-height)
      (fuel-amount (get fuel-invested rig-info))
      (extraction-complete (+ (get deployment-time rig-info) (get orbit-duration asteroid-info)))
    )
    (asserts! (not (var-get station-operational)) err-station-offline)
    (asserts! (>= current-cycle extraction-complete) err-extraction-incomplete)
    
    ;; Update extraction before recalling
    (try! (update-miner-extraction tx-sender asteroid-id))
    
    ;; Transfer fuel back to miner
    (try! (as-contract (stx-transfer? fuel-amount tx-sender tx-sender)))
    
    ;; Update station vault
    (var-set station-vault (- (var-get station-vault) fuel-amount))
    
    ;; Update asteroid total extracted
    (map-set asteroid-belts
      { asteroid-id: asteroid-id }
      (merge asteroid-info { total-extracted: (- (get total-extracted asteroid-info) fuel-amount) })
    )
    
    ;; Remove rig record
    (map-delete mining-rigs { miner: tx-sender, asteroid-id: asteroid-id })
    
    (ok fuel-amount)
  )
)

;; Extract mined resources
(define-public (extract-resources (asteroid-id uint))
  (let
    (
      (rig-info (unwrap! (get-mining-rig tx-sender asteroid-id) err-not-mining))
      (extractable-resources (unwrap! (calculate-extractable-resources tx-sender asteroid-id) (err u0)))
      (total-extraction (+ extractable-resources (get resources-mined rig-info)))
    )
    (asserts! (not (var-get station-operational)) err-station-offline)
    (asserts! (> total-extraction u0) err-invalid-fuel)
    (asserts! (>= (var-get resource-stockpile) total-extraction) err-insufficient-fuel)
    
    ;; Transfer resources to miner
    (try! (as-contract (stx-transfer? total-extraction tx-sender tx-sender)))
    
    ;; Update resource stockpile
    (var-set resource-stockpile (- (var-get resource-stockpile) total-extraction))
    
    ;; Reset miner resources
    (let
      (
        (current-cycle stacks-block-height)
      )
      (map-set mining-rigs
        { miner: tx-sender, asteroid-id: asteroid-id }
        (merge rig-info {
          last-extraction: current-cycle,
          resources-mined: u0
        })
      )
    )
    
    (ok total-extraction)
  )
)

;; Replenish resource stockpile (commander only)
(define-public (replenish-stockpile (amount uint))
  (begin
    (asserts! (is-station-commander tx-sender) err-commander-only)
    (asserts! (> amount u0) err-invalid-fuel)
    (asserts! (>= (stx-get-balance tx-sender) amount) err-insufficient-fuel)
    
    ;; Transfer STX to contract for stockpile
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update resource stockpile
    (var-set resource-stockpile (+ (var-get resource-stockpile) amount))
    
    (ok true)
  )
)

;; Update asteroid settings (commander only)
(define-public (update-asteroid (asteroid-id uint) (extraction-yield uint) (minable bool))
  (let
    (
      (asteroid-info (unwrap! (get-asteroid-info asteroid-id) err-asteroid-not-found))
    )
    (asserts! (is-station-commander tx-sender) err-commander-only)
    (asserts! (> extraction-yield u0) err-invalid-fuel)
    
    (map-set asteroid-belts
      { asteroid-id: asteroid-id }
      (merge asteroid-info {
        extraction-yield: extraction-yield,
        minable: minable
      })
    )
    
    (ok true)
  )
)

;; Toggle station operational status (commander only)
(define-public (toggle-station-status)
  (begin
    (asserts! (is-station-commander tx-sender) err-commander-only)
    (var-set station-operational (not (var-get station-operational)))
    (ok (var-get station-operational))
  )
)

;; Transfer station command (commander only)
(define-public (transfer-command (new-commander principal))
  (begin
    (asserts! (is-station-commander tx-sender) err-commander-only)
    (var-set station-commander new-commander)
    (ok true)
  )
)

;; Emergency evacuation (commander only) - for station upgrades or emergencies
(define-public (emergency-evacuation (amount uint))
  (begin
    (asserts! (is-station-commander tx-sender) err-commander-only)
    (asserts! (>= (var-get station-vault) amount) err-insufficient-fuel)
    
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (var-set station-vault (- (var-get station-vault) amount))
    
    (ok amount)
  )
)