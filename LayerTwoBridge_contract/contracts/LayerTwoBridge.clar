
;; title: LayerTwoBridge
;; version: 1.0.0
;; summary: Cross-chain AMM liquidity pool connecting Bitcoin Layer 2 solutions with Stacks
;; description: LayerTwoBridge enables seamless liquidity provision and token swaps between
;;              Bitcoin Layer 2 networks and Stacks, providing AMM functionality for cross-chain DeFi

;; traits
;; SIP-010 Fungible Token Standard
(define-trait sip-010-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-name () (response (string-ascii 32) uint))
    (get-symbol () (response (string-ascii 10) uint))
    (get-decimals () (response uint uint))
    (get-balance (principal) (response uint uint))
    (get-total-supply () (response uint uint))
    (get-token-uri () (response (optional (string-utf8 256)) uint))
  )
)

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-INSUFFICIENT-BALANCE (err u103))
(define-constant ERR-INSUFFICIENT-LIQUIDITY (err u104))
(define-constant ERR-INVALID-TOKEN (err u105))
(define-constant ERR-POOL-NOT-EXISTS (err u106))
(define-constant ERR-POOL-ALREADY-EXISTS (err u107))
(define-constant ERR-SLIPPAGE-TOO-HIGH (err u108))
(define-constant ERR-INVALID-FEE (err u109))

;; Fee percentage in basis points (100 = 1%)
(define-constant DEFAULT-FEE u30) ;; 0.3%
(define-constant MAX-FEE u1000) ;; 10%
(define-constant BASIS-POINTS u10000)

;; data vars
(define-data-var contract-owner principal CONTRACT-OWNER)
(define-data-var protocol-fee-rate uint DEFAULT-FEE)
(define-data-var emergency-pause bool false)
(define-data-var total-pools uint u0)

;; data maps
;; Pool information: token-a -> token-b -> pool-data
(define-map pools
  { token-a: principal, token-b: principal }
  {
    reserve-a: uint,
    reserve-b: uint,
    total-supply: uint,
    fee-rate: uint,
    last-update: uint
  }
)

;; User liquidity positions
(define-map liquidity-positions
  { user: principal, token-a: principal, token-b: principal }
  { liquidity-tokens: uint }
)

;; Cross-chain bridge mappings (for future L2 integration)
(define-map bridge-tokens
  { stacks-token: principal }
  { l2-token-id: (string-ascii 64), l2-network: (string-ascii 32) }
)

;; Authorized bridge operators
(define-map bridge-operators principal bool)

;; public functions

;; Initialize a new liquidity pool
(define-public (create-pool (token-a <sip-010-trait>) (token-b <sip-010-trait>) (initial-a uint) (initial-b uint))
  (let (
    (token-a-addr (contract-of token-a))
    (token-b-addr (contract-of token-b))
    (sorted-tokens (sort-tokens token-a-addr token-b-addr))
    (token-x (get token-a sorted-tokens))
    (token-y (get token-b sorted-tokens))
    (amount-x (if (is-eq token-a-addr token-x) initial-a initial-b))
    (amount-y (if (is-eq token-a-addr token-x) initial-b initial-a))
  )
    (asserts! (not (var-get emergency-pause)) ERR-NOT-AUTHORIZED)
    (asserts! (> initial-a u0) ERR-INVALID-AMOUNT)
    (asserts! (> initial-b u0) ERR-INVALID-AMOUNT)
    (asserts! (is-none (map-get? pools { token-a: token-x, token-b: token-y })) ERR-POOL-ALREADY-EXISTS)

    ;; Transfer tokens from user to contract
    (try! (contract-call? token-a transfer amount-x tx-sender (as-contract tx-sender) none))
    (try! (contract-call? token-b transfer amount-y tx-sender (as-contract tx-sender) none))

    ;; Calculate initial liquidity tokens (simplified geometric mean)
    (let ((initial-liquidity (calculate-initial-liquidity amount-x amount-y)))
      ;; Store pool data
      (map-set pools
        { token-a: token-x, token-b: token-y }
        {
          reserve-a: amount-x,
          reserve-b: amount-y,
          total-supply: initial-liquidity,
          fee-rate: (var-get protocol-fee-rate),
          last-update: block-height
        }
      )

      ;; Give liquidity tokens to user
      (map-set liquidity-positions
        { user: tx-sender, token-a: token-x, token-b: token-y }
        { liquidity-tokens: initial-liquidity }
      )

      ;; Update pool count
      (var-set total-pools (+ (var-get total-pools) u1))

      (ok initial-liquidity)
    )
  )
)

;; Add liquidity to existing pool
(define-public (add-liquidity (token-a <sip-010-trait>) (token-b <sip-010-trait>) (amount-a uint) (amount-b uint) (min-liquidity uint))
  (let (
    (token-a-addr (contract-of token-a))
    (token-b-addr (contract-of token-b))
    (sorted-tokens (sort-tokens token-a-addr token-b-addr))
    (token-x (get token-a sorted-tokens))
    (token-y (get token-b sorted-tokens))
    (pool-data (unwrap! (map-get? pools { token-a: token-x, token-b: token-y }) ERR-POOL-NOT-EXISTS))
    (reserve-x (get reserve-a pool-data))
    (reserve-y (get reserve-b pool-data))
    (total-supply (get total-supply pool-data))
    (amount-x (if (is-eq token-a-addr token-x) amount-a amount-b))
    (amount-y (if (is-eq token-a-addr token-x) amount-b amount-a))
  )
    (asserts! (not (var-get emergency-pause)) ERR-NOT-AUTHORIZED)
    (asserts! (> amount-x u0) ERR-INVALID-AMOUNT)
    (asserts! (> amount-y u0) ERR-INVALID-AMOUNT)

    ;; Calculate optimal amounts and liquidity tokens
    (let (
      (optimal-amount-y (/ (* amount-x reserve-y) reserve-x))
      (optimal-amount-x (/ (* amount-y reserve-x) reserve-y))
      (final-amount-x (if (<= optimal-amount-y amount-y) amount-x optimal-amount-x))
      (final-amount-y (if (<= optimal-amount-y amount-y) optimal-amount-y amount-y))
      (liquidity-a (/ (* final-amount-x total-supply) reserve-x))
      (liquidity-b (/ (* final-amount-y total-supply) reserve-y))
      (liquidity-minted (if (< liquidity-a liquidity-b) liquidity-a liquidity-b))
    )
      (asserts! (>= liquidity-minted min-liquidity) ERR-SLIPPAGE-TOO-HIGH)

      ;; Transfer tokens
      (try! (contract-call? token-a transfer (if (is-eq token-a-addr token-x) final-amount-x final-amount-y) tx-sender (as-contract tx-sender) none))
      (try! (contract-call? token-b transfer (if (is-eq token-a-addr token-x) final-amount-y final-amount-x) tx-sender (as-contract tx-sender) none))

      ;; Update pool reserves
      (map-set pools
        { token-a: token-x, token-b: token-y }
        (merge pool-data {
          reserve-a: (+ reserve-x final-amount-x),
          reserve-b: (+ reserve-y final-amount-y),
          total-supply: (+ total-supply liquidity-minted),
          last-update: block-height
        })
      )

      ;; Update user position
      (let ((current-position (default-to { liquidity-tokens: u0 } (map-get? liquidity-positions { user: tx-sender, token-a: token-x, token-b: token-y }))))
        (map-set liquidity-positions
          { user: tx-sender, token-a: token-x, token-b: token-y }
          { liquidity-tokens: (+ (get liquidity-tokens current-position) liquidity-minted) }
        )
      )

      (ok liquidity-minted)
    )
  )
)

;; Remove liquidity from pool
(define-public (remove-liquidity (token-a <sip-010-trait>) (token-b <sip-010-trait>) (liquidity-amount uint) (min-a uint) (min-b uint))
  (let (
    (token-a-addr (contract-of token-a))
    (token-b-addr (contract-of token-b))
    (sorted-tokens (sort-tokens token-a-addr token-b-addr))
    (token-x (get token-a sorted-tokens))
    (token-y (get token-b sorted-tokens))
    (pool-data (unwrap! (map-get? pools { token-a: token-x, token-b: token-y }) ERR-POOL-NOT-EXISTS))
    (user-position (unwrap! (map-get? liquidity-positions { user: tx-sender, token-a: token-x, token-b: token-y }) ERR-INSUFFICIENT-BALANCE))
    (reserve-x (get reserve-a pool-data))
    (reserve-y (get reserve-b pool-data))
    (total-supply (get total-supply pool-data))
    (user-liquidity (get liquidity-tokens user-position))
  )
    (asserts! (>= user-liquidity liquidity-amount) ERR-INSUFFICIENT-BALANCE)
    (asserts! (> liquidity-amount u0) ERR-INVALID-AMOUNT)

    ;; Calculate token amounts to return
    (let (
      (amount-x (/ (* liquidity-amount reserve-x) total-supply))
      (amount-y (/ (* liquidity-amount reserve-y) total-supply))
      (amount-a-out (if (is-eq token-a-addr token-x) amount-x amount-y))
      (amount-b-out (if (is-eq token-a-addr token-x) amount-y amount-x))
    )
      (asserts! (>= amount-a-out min-a) ERR-SLIPPAGE-TOO-HIGH)
      (asserts! (>= amount-b-out min-b) ERR-SLIPPAGE-TOO-HIGH)

      ;; Transfer tokens back to user
      (try! (as-contract (contract-call? token-a transfer amount-a-out tx-sender tx-sender none)))
      (try! (as-contract (contract-call? token-b transfer amount-b-out tx-sender tx-sender none)))

      ;; Update pool reserves
      (map-set pools
        { token-a: token-x, token-b: token-y }
        (merge pool-data {
          reserve-a: (- reserve-x amount-x),
          reserve-b: (- reserve-y amount-y),
          total-supply: (- total-supply liquidity-amount),
          last-update: block-height
        })
      )

      ;; Update user position
      (map-set liquidity-positions
        { user: tx-sender, token-a: token-x, token-b: token-y }
        { liquidity-tokens: (- user-liquidity liquidity-amount) }
      )

      (ok { amount-a: amount-a-out, amount-b: amount-b-out })
    )
  )
)

;; Swap tokens
(define-public (swap-exact-tokens-for-tokens (token-in <sip-010-trait>) (token-out <sip-010-trait>) (amount-in uint) (min-amount-out uint))
  (let (
    (token-in-addr (contract-of token-in))
    (token-out-addr (contract-of token-out))
    (sorted-tokens (sort-tokens token-in-addr token-out-addr))
    (token-x (get token-a sorted-tokens))
    (token-y (get token-b sorted-tokens))
    (pool-data (unwrap! (map-get? pools { token-a: token-x, token-b: token-y }) ERR-POOL-NOT-EXISTS))
    (is-token-in-x (is-eq token-in-addr token-x))
    (reserve-in (if is-token-in-x (get reserve-a pool-data) (get reserve-b pool-data)))
    (reserve-out (if is-token-in-x (get reserve-b pool-data) (get reserve-a pool-data)))
    (fee-rate (get fee-rate pool-data))
  )
    (asserts! (not (var-get emergency-pause)) ERR-NOT-AUTHORIZED)
    (asserts! (> amount-in u0) ERR-INVALID-AMOUNT)

    ;; Calculate output amount with fee
    (let ((amount-out (get-amount-out amount-in reserve-in reserve-out fee-rate)))
      (asserts! (>= amount-out min-amount-out) ERR-SLIPPAGE-TOO-HIGH)

      ;; Transfer input tokens to contract
      (try! (contract-call? token-in transfer amount-in tx-sender (as-contract tx-sender) none))

      ;; Transfer output tokens to user
      (try! (as-contract (contract-call? token-out transfer amount-out tx-sender tx-sender none)))

      ;; Update pool reserves
      (map-set pools
        { token-a: token-x, token-b: token-y }
        (merge pool-data {
          reserve-a: (if is-token-in-x (+ (get reserve-a pool-data) amount-in) (- (get reserve-a pool-data) amount-out)),
          reserve-b: (if is-token-in-x (- (get reserve-b pool-data) amount-out) (+ (get reserve-b pool-data) amount-in)),
          last-update: block-height
        })
      )

      (ok amount-out)
    )
  )
)

;; Admin functions
(define-public (set-protocol-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-OWNER-ONLY)
    (asserts! (<= new-fee MAX-FEE) ERR-INVALID-FEE)
    (var-set protocol-fee-rate new-fee)
    (ok true)
  )
)

(define-public (set-emergency-pause (pause bool))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-OWNER-ONLY)
    (var-set emergency-pause pause)
    (ok true)
  )
)

(define-public (set-bridge-operator (operator principal) (authorized bool))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-OWNER-ONLY)
    (map-set bridge-operators operator authorized)
    (ok true)
  )
)

;; Cross-chain bridge functions (for future L2 integration)
(define-public (register-bridge-token (stacks-token principal) (l2-token-id (string-ascii 64)) (l2-network (string-ascii 32)))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-OWNER-ONLY)
    (map-set bridge-tokens
      { stacks-token: stacks-token }
      { l2-token-id: l2-token-id, l2-network: l2-network }
    )
    (ok true)
  )
)

;; read only functions

;; Get pool information
(define-read-only (get-pool (token-a principal) (token-b principal))
  (let ((sorted-tokens (sort-tokens token-a token-b)))
    (map-get? pools { token-a: (get token-a sorted-tokens), token-b: (get token-b sorted-tokens) })
  )
)

;; Get user liquidity position
(define-read-only (get-user-liquidity (user principal) (token-a principal) (token-b principal))
  (let ((sorted-tokens (sort-tokens token-a token-b)))
    (map-get? liquidity-positions { user: user, token-a: (get token-a sorted-tokens), token-b: (get token-b sorted-tokens) })
  )
)

;; Get output amount for swap
(define-read-only (get-amount-out (amount-in uint) (reserve-in uint) (reserve-out uint) (fee-rate uint))
  (let (
    (amount-in-with-fee (* amount-in (- BASIS-POINTS fee-rate)))
    (numerator (* amount-in-with-fee reserve-out))
    (denominator (+ (* reserve-in BASIS-POINTS) amount-in-with-fee))
  )
    (/ numerator denominator)
  )
)

;; Get input amount for desired output
(define-read-only (get-amount-in (amount-out uint) (reserve-in uint) (reserve-out uint) (fee-rate uint))
  (let (
    (numerator (* (* reserve-in amount-out) BASIS-POINTS))
    (denominator (* (- reserve-out amount-out) (- BASIS-POINTS fee-rate)))
  )
    (+ (/ numerator denominator) u1)
  )
)

;; Get bridge token mapping
(define-read-only (get-bridge-token (stacks-token principal))
  (map-get? bridge-tokens { stacks-token: stacks-token })
)

;; Check if address is authorized bridge operator
(define-read-only (is-bridge-operator (operator principal))
  (default-to false (map-get? bridge-operators operator))
)

;; Get contract state
(define-read-only (get-contract-info)
  {
    owner: (var-get contract-owner),
    protocol-fee-rate: (var-get protocol-fee-rate),
    emergency-pause: (var-get emergency-pause),
    total-pools: (var-get total-pools)
  }
)

;; private functions

;; Calculate initial liquidity (simplified approach to avoid recursion)
(define-private (calculate-initial-liquidity (amount-a uint) (amount-b uint))
  (let ((product (* amount-a amount-b)))
    (if (< product u1000000)
      ;; For small values, use a simple approximation
      (/ (+ amount-a amount-b) u2)
      ;; For larger values, use a non-recursive approximation
      (let ((approx (/ product u1000)))
        (if (> approx u1000)
          approx
          (if (> amount-a amount-b) amount-a amount-b)
        )
      )
    )
  )
)

;; Convert single byte to uint
(define-private (byte-to-uint (byte (buff 1)))
  (buff-to-uint-be byte)
)

;; Convert principal to uint for comparison (simplified)
(define-private (principal-to-uint (addr principal))
  (let ((addr-bytes (unwrap-panic (to-consensus-buff? addr))))
    (fold + (map byte-to-uint addr-bytes) u0)
  )
)

;; Sort two token addresses for consistent pool identification
(define-private (sort-tokens (token-a principal) (token-b principal))
  (if (< (principal-to-uint token-a) (principal-to-uint token-b))
    { token-a: token-a, token-b: token-b }
    { token-a: token-b, token-b: token-a }
  )
)
