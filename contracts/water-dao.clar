;; Water Infrastructure DAO Smart Contract
;; A decentralized system for funding and managing clean water infrastructure projects

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-proposal-not-active (err u104))
(define-constant err-already-voted (err u105))
(define-constant err-voting-ended (err u106))
(define-constant err-voting-active (err u107))
(define-constant err-insufficient-tokens (err u108))
(define-constant err-proposal-not-approved (err u109))
(define-constant err-already-funded (err u110))
(define-constant err-invalid-amount (err u111))
(define-constant err-project-completed (err u112))
(define-constant err-invalid-status (err u113))

;; Token constants
(define-constant token-name "Water DAO Token")
(define-constant token-symbol "WATER")
(define-constant token-decimals u6)
(define-constant total-supply u1000000000000) ;; 1 million tokens with 6 decimals

;; Governance parameters
(define-constant proposal-deposit u10000000) ;; 10 tokens required to propose
(define-constant voting-period u1440) ;; Blocks (~10 days)
(define-constant quorum-threshold u250000) ;; 25% of total supply
(define-constant approval-threshold u600000) ;; 60% of votes needed

;; Project categories
(define-constant category-borehole u1)
(define-constant category-purification u2)
(define-constant category-distribution u3)
(define-constant category-maintenance u4)

;; Proposal status
(define-constant status-active u1)
(define-constant status-approved u2)
(define-constant status-rejected u3)
(define-constant status-funded u4)
(define-constant status-completed u5)
(define-constant status-cancelled u6)

;; Data Variables
(define-data-var proposal-count uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var total-projects-funded uint u0)
(define-data-var total-votes-cast uint u0)

;; Data Maps

;; Token balances
(define-map token-balances principal uint)

;; Proposal structure
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    location: (string-ascii 100),
    category: uint,
    funding-amount: uint,
    start-block: uint,
    end-block: uint,
    yes-votes: uint,
    no-votes: uint,
    status: uint,
    funded: bool,
    completion-date: (optional uint)
  }
)

;; Track votes per proposal per user
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote-amount: uint, vote-choice: bool }
)

;; Track user voting participation
(define-map voter-stats
  principal
  { proposals-voted: uint, total-voting-power: uint }
)

;; Track proposal deposits
(define-map proposal-deposits
  uint
  { depositor: principal, amount: uint, returned: bool }
)

;; Project milestones
(define-map project-milestones
  { proposal-id: uint, milestone-id: uint }
  { description: (string-ascii 200), completed: bool, completion-block: (optional uint) }
)

;; Treasury contributions
(define-map treasury-contributors
  principal
  uint
)

;; Read-only functions

(define-read-only (get-balance (account principal))
  (default-to u0 (map-get? token-balances account))
)

(define-read-only (get-total-supply)
  total-supply
)

(define-read-only (get-token-name)
  token-name
)

(define-read-only (get-token-symbol)
  token-symbol
)

(define-read-only (get-decimals)
  token-decimals
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-proposal-count)
  (var-get proposal-count)
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-voter-stats (voter principal))
  (default-to 
    { proposals-voted: u0, total-voting-power: u0 }
    (map-get? voter-stats voter)
  )
)

(define-read-only (get-total-projects-funded)
  (var-get total-projects-funded)
)

(define-read-only (get-total-votes-cast)
  (var-get total-votes-cast)
)

(define-read-only (has-voted (proposal-id uint) (voter principal))
  (is-some (map-get? votes { proposal-id: proposal-id, voter: voter }))
)

(define-read-only (get-proposal-deposit (proposal-id uint))
  (map-get? proposal-deposits proposal-id)
)

(define-read-only (get-milestone (proposal-id uint) (milestone-id uint))
  (map-get? project-milestones { proposal-id: proposal-id, milestone-id: milestone-id })
)

(define-read-only (get-treasury-contribution (contributor principal))
  (default-to u0 (map-get? treasury-contributors contributor))
)

(define-read-only (calculate-voting-power (voter principal))
  (get-balance voter)
)

(define-read-only (is-proposal-active (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (and 
              (is-eq (get status proposal) status-active)
              (<= stacks-block-height (get end-block proposal))
            )
    false
  )
)

(define-read-only (has-quorum (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (>= (+ (get yes-votes proposal) (get no-votes proposal)) quorum-threshold)
    false
  )
)

(define-read-only (is-approved (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal 
      (let
        (
          (total-votes (+ (get yes-votes proposal) (get no-votes proposal)))
          (approval-votes (if (> total-votes u0)
                            (/ (* (get yes-votes proposal) u1000000) total-votes)
                            u0))
        )
        (and 
          (has-quorum proposal-id)
          (>= approval-votes approval-threshold)
        )
      )
    false
  )
)

;; Private functions

(define-private (transfer-tokens (from principal) (to principal) (amount uint))
  (let
    (
      (from-balance (get-balance from))
      (to-balance (get-balance to))
    )
    (if (>= from-balance amount)
      (begin
        (map-set token-balances from (- from-balance amount))
        (map-set token-balances to (+ to-balance amount))
        (ok true)
      )
      err-insufficient-balance
    )
  )
)

;; Public functions

;; Initialize token distribution
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set token-balances contract-owner total-supply)
    (ok true)
  )
)

;; Transfer tokens
(define-public (transfer (amount uint) (recipient principal))
  (begin
    (asserts! (> amount u0) err-invalid-amount)
    (transfer-tokens tx-sender recipient amount)
  )
)

;; Contribute to treasury
(define-public (contribute-to-treasury (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-amount)
    (try! (transfer-tokens tx-sender (as-contract tx-sender) amount))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (map-set treasury-contributors
      tx-sender
      (+ (get-treasury-contribution tx-sender) amount)
    )
    (ok true)
  )
)

;; Create a new proposal
(define-public (create-proposal 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (location (string-ascii 100))
  (category uint)
  (funding-amount uint)
)
  (let
    (
      (proposer-balance (get-balance tx-sender))
      (new-proposal-id (+ (var-get proposal-count) u1))
      (current-block stacks-block-height)
    )
    (asserts! (>= proposer-balance proposal-deposit) err-insufficient-tokens)
    (asserts! (> funding-amount u0) err-invalid-amount)
    (asserts! (or 
                (is-eq category category-borehole)
                (is-eq category category-purification)
                (is-eq category category-distribution)
                (is-eq category category-maintenance)
              ) err-invalid-status)
    
    ;; Lock deposit
    (try! (transfer-tokens tx-sender (as-contract tx-sender) proposal-deposit))
    
    ;; Create proposal
    (map-set proposals new-proposal-id {
      proposer: tx-sender,
      title: title,
      description: description,
      location: location,
      category: category,
      funding-amount: funding-amount,
      start-block: current-block,
      end-block: (+ current-block voting-period),
      yes-votes: u0,
      no-votes: u0,
      status: status-active,
      funded: false,
      completion-date: none
    })
    
    ;; Record deposit
    (map-set proposal-deposits new-proposal-id {
      depositor: tx-sender,
      amount: proposal-deposit,
      returned: false
    })
    
    (var-set proposal-count new-proposal-id)
    (ok new-proposal-id)
  )
)

;; Vote on a proposal
(define-public (vote (proposal-id uint) (vote-yes bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (voter-balance (get-balance tx-sender))
      (current-stats (get-voter-stats tx-sender))
    )
    (asserts! (is-eq (get status proposal) status-active) err-proposal-not-active)
    (asserts! (<= stacks-block-height (get end-block proposal)) err-voting-ended)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) err-already-voted)
    (asserts! (> voter-balance u0) err-insufficient-tokens)
    
    ;; Record vote
    (map-set votes 
      { proposal-id: proposal-id, voter: tx-sender }
      { vote-amount: voter-balance, vote-choice: vote-yes }
    )
    
    ;; Update proposal vote counts
    (map-set proposals proposal-id
      (merge proposal {
        yes-votes: (if vote-yes 
                      (+ (get yes-votes proposal) voter-balance)
                      (get yes-votes proposal)),
        no-votes: (if vote-yes
                     (get no-votes proposal)
                     (+ (get no-votes proposal) voter-balance))
      })
    )
    
    ;; Update voter statistics
    (map-set voter-stats tx-sender {
      proposals-voted: (+ (get proposals-voted current-stats) u1),
      total-voting-power: (+ (get total-voting-power current-stats) voter-balance)
    })
    
    (var-set total-votes-cast (+ (var-get total-votes-cast) u1))
    (ok true)
  )
)

;; Finalize proposal after voting period
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (deposit-info (unwrap! (map-get? proposal-deposits proposal-id) err-not-found))
    )
    (asserts! (is-eq (get status proposal) status-active) err-proposal-not-active)
    (asserts! (> stacks-block-height (get end-block proposal)) err-voting-active)
    
    ;; Determine outcome
    (let
      (
        (approved (is-approved proposal-id))
        (new-status (if approved status-approved status-rejected))
      )
      ;; Update proposal status
      (map-set proposals proposal-id
        (merge proposal { status: new-status })
      )
      
      ;; Return deposit if approved, forfeit if rejected
      (if approved
        (begin
          (try! (as-contract (transfer-tokens tx-sender (get depositor deposit-info) (get amount deposit-info))))
          (map-set proposal-deposits proposal-id
            (merge deposit-info { returned: true })
          )
          (ok true)
        )
        (ok true)
      )
    )
  )
)

;; Disburse funds for approved proposal
(define-public (disburse-funds (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
    )
    (asserts! (is-eq (get status proposal) status-approved) err-proposal-not-approved)
    (asserts! (not (get funded proposal)) err-already-funded)
    (asserts! (>= (var-get treasury-balance) (get funding-amount proposal)) err-insufficient-balance)
    
    ;; Transfer funds to proposer
    (try! (as-contract (transfer-tokens tx-sender (get proposer proposal) (get funding-amount proposal))))
    
    ;; Update treasury and proposal
    (var-set treasury-balance (- (var-get treasury-balance) (get funding-amount proposal)))
    (map-set proposals proposal-id
      (merge proposal { 
        funded: true,
        status: status-funded 
      })
    )
    
    (var-set total-projects-funded (+ (var-get total-projects-funded) u1))
    (ok true)
  )
)

;; Add project milestone
(define-public (add-milestone (proposal-id uint) (milestone-id uint) (description (string-ascii 200)))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get proposer proposal)) err-unauthorized)
    (asserts! (is-eq (get status proposal) status-funded) err-invalid-status)
    
    (map-set project-milestones
      { proposal-id: proposal-id, milestone-id: milestone-id }
      { description: description, completed: false, completion-block: none }
    )
    (ok true)
  )
)

;; Complete milestone
(define-public (complete-milestone (proposal-id uint) (milestone-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (milestone (unwrap! (map-get? project-milestones { proposal-id: proposal-id, milestone-id: milestone-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get proposer proposal)) err-unauthorized)
    (asserts! (not (get completed milestone)) err-project-completed)
    
    (map-set project-milestones
      { proposal-id: proposal-id, milestone-id: milestone-id }
      (merge milestone { 
        completed: true, 
        completion-block: (some stacks-block-height) 
      })
    )
    (ok true)
  )
)

;; Mark project as completed
(define-public (complete-project (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get proposer proposal)) err-unauthorized)
    (asserts! (is-eq (get status proposal) status-funded) err-invalid-status)
    
    (map-set proposals proposal-id
      (merge proposal { 
        status: status-completed,
        completion-date: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

;; Cancel proposal (only by proposer before voting ends)
(define-public (cancel-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (deposit-info (unwrap! (map-get? proposal-deposits proposal-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get proposer proposal)) err-unauthorized)
    (asserts! (is-eq (get status proposal) status-active) err-proposal-not-active)
    (asserts! (<= stacks-block-height (get end-block proposal)) err-voting-ended)
    
    ;; Return deposit
    (try! (as-contract (transfer-tokens tx-sender (get depositor deposit-info) (get amount deposit-info))))
    
    ;; Update status
    (map-set proposals proposal-id
      (merge proposal { status: status-cancelled })
    )
    
    (map-set proposal-deposits proposal-id
      (merge deposit-info { returned: true })
    )
    
    (ok true)
  )
)

;; Distribute tokens to address (only contract owner)
(define-public (distribute-tokens (recipient principal) (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-amount)
    (transfer-tokens contract-owner recipient amount)
  )
)

;; title: water-dao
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

