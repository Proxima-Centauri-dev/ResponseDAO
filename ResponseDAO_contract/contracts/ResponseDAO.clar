;; title: ResponseDAO
;; version: 1.0.0
;; summary: Emergency response voting contract for time-critical decision-making
;; description: Features accelerated voting windows and oracle-verified crisis authorization

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-proposal-not-found (err u102))
(define-constant err-voting-closed (err u103))
(define-constant err-already-voted (err u104))
(define-constant err-invalid-crisis-level (err u105))
(define-constant err-oracle-not-verified (err u106))
(define-constant err-proposal-executed (err u107))
(define-constant err-quorum-not-met (err u108))
(define-constant err-emergency-expired (err u109))

;; Crisis severity levels
(define-constant CRISIS-LEVEL-LOW u1)
(define-constant CRISIS-LEVEL-MEDIUM u2)
(define-constant CRISIS-LEVEL-HIGH u3)
(define-constant CRISIS-LEVEL-CRITICAL u4)

;; Voting windows (in blocks) - accelerated based on crisis level
(define-constant VOTING-WINDOW-LOW u1440)      ;; ~10 days
(define-constant VOTING-WINDOW-MEDIUM u720)    ;; ~5 days
(define-constant VOTING-WINDOW-HIGH u144)      ;; ~1 day
(define-constant VOTING-WINDOW-CRITICAL u36)   ;; ~6 hours

;; Quorum requirements (percentage in basis points, 10000 = 100%)
(define-constant QUORUM-LOW u3000)      ;; 30%
(define-constant QUORUM-MEDIUM u2000)   ;; 20%
(define-constant QUORUM-HIGH u1500)     ;; 15%
(define-constant QUORUM-CRITICAL u1000) ;; 10%

;; data vars
(define-data-var proposal-nonce uint u0)
(define-data-var total-voters uint u0)
(define-data-var emergency-mode-active bool false)
(define-data-var emergency-mode-expiry uint u0)

;; data maps
;; Oracle verification
(define-map authorized-oracles principal bool)

;; Voter registration
(define-map registered-voters principal bool)
(define-map voter-power principal uint)

;; Proposals
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    crisis-level: uint,
    oracle-verified: bool,
    oracle-verifier: (optional principal),
    start-block: uint,
    end-block: uint,
    votes-for: uint,
    votes-against: uint,
    total-votes-cast: uint,
    executed: bool,
    passed: bool
  }
)

;; Vote tracking
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool, power: uint }
)

;; Emergency actions log
(define-map emergency-actions
  uint
  {
    timestamp: uint,
    action-type: (string-ascii 50),
    authorized-by: principal
  }
)

;; public functions

;; Initialize contract and set owner as first oracle
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-oracles contract-owner true)
    (ok true)
  )
)

;; Register as a voter
(define-public (register-voter)
  (let ((voter tx-sender))
    (map-set registered-voters voter true)
    (map-set voter-power voter u1)
    (var-set total-voters (+ (var-get total-voters) u1))
    (ok true)
  )
)

;; Add authorized oracle (owner only)
(define-public (add-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-oracles oracle true))
  )
)

;; Remove oracle (owner only)
(define-public (remove-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-oracles oracle))
  )
)

;; Increase voter power (owner only)
(define-public (set-voter-power (voter principal) (power uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? registered-voters voter)) err-not-authorized)
    (ok (map-set voter-power voter power))
  )
)

;; Create emergency proposal
(define-public (create-proposal
  (title (string-ascii 100))
  (description (string-ascii 500))
  (crisis-level uint))
  (let
    (
      (proposal-id (var-get proposal-nonce))
      (voting-window (get-voting-window crisis-level))
      (current-block stacks-block-height)
    )
    (asserts! (is-some (map-get? registered-voters tx-sender)) err-not-authorized)
    (asserts! (is-valid-crisis-level crisis-level) err-invalid-crisis-level)

    (map-set proposals proposal-id
      {
        proposer: tx-sender,
        title: title,
        description: description,
        crisis-level: crisis-level,
        oracle-verified: false,
        oracle-verifier: none,
        start-block: current-block,
        end-block: (+ current-block voting-window),
        votes-for: u0,
        votes-against: u0,
        total-votes-cast: u0,
        executed: false,
        passed: false
      }
    )
    (var-set proposal-nonce (+ proposal-id u1))
    (ok proposal-id)
  )
)

;; Oracle verification of crisis
(define-public (verify-crisis (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (oracle tx-sender)
    )
    (asserts! (is-some (map-get? authorized-oracles oracle)) err-not-authorized)
    (map-set proposals proposal-id
      (merge proposal {
        oracle-verified: true,
        oracle-verifier: (some oracle)
      })
    )
    (ok true)
  )
)

;; Cast vote on proposal
(define-public (cast-vote (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (voter tx-sender)
      (power (default-to u1 (map-get? voter-power voter)))
      (current-block stacks-block-height)
    )
    (asserts! (is-some (map-get? registered-voters voter)) err-not-authorized)
    (asserts! (<= current-block (get end-block proposal)) err-voting-closed)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: voter }))
              err-already-voted)

    ;; Record vote
    (map-set votes
      { proposal-id: proposal-id, voter: voter }
      { vote: vote-for, power: power }
    )

    ;; Update proposal vote counts
    (map-set proposals proposal-id
      (merge proposal {
        votes-for: (if vote-for
                      (+ (get votes-for proposal) power)
                      (get votes-for proposal)),
        votes-against: (if vote-for
                          (get votes-against proposal)
                          (+ (get votes-against proposal) power)),
        total-votes-cast: (+ (get total-votes-cast proposal) power)
      })
    )
    (ok true)
  )
)

;; Execute proposal after voting ends
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (current-block stacks-block-height)
      (quorum-required (get-quorum-requirement (get crisis-level proposal)))
      (total-power (get-total-voting-power))
      (votes-cast (get total-votes-cast proposal))
      (quorum-met (>= (* votes-cast u10000) (* total-power quorum-required)))
      (passed (and quorum-met (> (get votes-for proposal) (get votes-against proposal))))
    )
    (asserts! (> current-block (get end-block proposal)) err-voting-closed)
    (asserts! (not (get executed proposal)) err-proposal-executed)

    ;; High and Critical crisis levels require oracle verification
    (asserts! (or (< (get crisis-level proposal) CRISIS-LEVEL-HIGH)
                  (get oracle-verified proposal))
              err-oracle-not-verified)

    (asserts! quorum-met err-quorum-not-met)

    ;; Update proposal status
    (map-set proposals proposal-id
      (merge proposal {
        executed: true,
        passed: passed
      })
    )

    ;; Activate emergency mode if critical and passed
    (if (and passed (is-eq (get crisis-level proposal) CRISIS-LEVEL-CRITICAL))
      (begin
        (var-set emergency-mode-active true)
        (var-set emergency-mode-expiry (+ current-block u1440)) ;; 10 days
        (map-set emergency-actions proposal-id {
          timestamp: current-block,
          action-type: "EMERGENCY_MODE_ACTIVATED",
          authorized-by: (get proposer proposal)
        })
        (ok { executed: true, passed: passed, emergency-activated: true })
      )
      (ok { executed: true, passed: passed, emergency-activated: false })
    )
  )
)

;; Deactivate emergency mode (owner or after expiry)
(define-public (deactivate-emergency-mode)
  (let ((current-block stacks-block-height))
    (asserts! (var-get emergency-mode-active) err-emergency-expired)
    (asserts! (or (is-eq tx-sender contract-owner)
                  (>= current-block (var-get emergency-mode-expiry)))
              err-owner-only)
    (var-set emergency-mode-active false)
    (ok true)
  )
)

;; read only functions

;; Check if address is authorized oracle
(define-read-only (is-oracle (address principal))
  (default-to false (map-get? authorized-oracles address))
)

;; Check if address is registered voter
(define-read-only (is-registered-voter (address principal))
  (default-to false (map-get? registered-voters address))
)

;; Get voter power
(define-read-only (get-voter-power (voter principal))
  (default-to u0 (map-get? voter-power voter))
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Get vote details
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get current proposal count
(define-read-only (get-proposal-count)
  (var-get proposal-nonce)
)

;; Get total registered voters
(define-read-only (get-total-voters)
  (var-get total-voters)
)

;; Check if emergency mode is active
(define-read-only (is-emergency-mode-active)
  {
    active: (var-get emergency-mode-active),
    expiry: (var-get emergency-mode-expiry)
  }
)

;; Get emergency action details
(define-read-only (get-emergency-action (proposal-id uint))
  (map-get? emergency-actions proposal-id)
)

;; Get proposal voting status
(define-read-only (get-voting-status (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
    (let
      (
        (current-block stacks-block-height)
        (is-active (and (>= current-block (get start-block proposal))
                       (<= current-block (get end-block proposal))))
        (blocks-remaining (if (<= current-block (get end-block proposal))
                            (- (get end-block proposal) current-block)
                            u0))
      )
      (ok {
        is-active: is-active,
        blocks-remaining: blocks-remaining,
        votes-for: (get votes-for proposal),
        votes-against: (get votes-against proposal),
        total-votes-cast: (get total-votes-cast proposal),
        oracle-verified: (get oracle-verified proposal)
      })
    )
    err-proposal-not-found
  )
)

;; private functions

;; Validate crisis level
(define-private (is-valid-crisis-level (level uint))
  (and (>= level CRISIS-LEVEL-LOW) (<= level CRISIS-LEVEL-CRITICAL))
)

;; Get voting window based on crisis level
(define-private (get-voting-window (crisis-level uint))
  (if (is-eq crisis-level CRISIS-LEVEL-CRITICAL)
    VOTING-WINDOW-CRITICAL
    (if (is-eq crisis-level CRISIS-LEVEL-HIGH)
      VOTING-WINDOW-HIGH
      (if (is-eq crisis-level CRISIS-LEVEL-MEDIUM)
        VOTING-WINDOW-MEDIUM
        VOTING-WINDOW-LOW
      )
    )
  )
)

;; Get quorum requirement based on crisis level
(define-private (get-quorum-requirement (crisis-level uint))
  (if (is-eq crisis-level CRISIS-LEVEL-CRITICAL)
    QUORUM-CRITICAL
    (if (is-eq crisis-level CRISIS-LEVEL-HIGH)
      QUORUM-HIGH
      (if (is-eq crisis-level CRISIS-LEVEL-MEDIUM)
        QUORUM-MEDIUM
        QUORUM-LOW
      )
    )
  )
)

;; Calculate total voting power
(define-private (get-total-voting-power)
  (var-get total-voters)
)
