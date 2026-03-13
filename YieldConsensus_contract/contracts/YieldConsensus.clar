;; title: YieldConsensus
;; version: 1.0.0
;; summary: Profit-sharing ratification, investor-distribution approvals, and reinvestment mandates
;; description: YieldConsensus coordinates consensus-driven yield management where investors
;;   vote on how profits are allocated - distributed to stakeholders or reinvested.

;; ========================================
;; Constants
;; ========================================

;; Contract deployer is the admin
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u1000))
(define-constant ERR_NOT_INVESTOR (err u1001))
(define-constant ERR_ALREADY_INVESTOR (err u1002))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u1003))
(define-constant ERR_PROPOSAL_NOT_ACTIVE (err u1004))
(define-constant ERR_ALREADY_VOTED (err u1005))
(define-constant ERR_PROPOSAL_EXPIRED (err u1006))
(define-constant ERR_INVALID_AMOUNT (err u1007))
(define-constant ERR_INSUFFICIENT_TREASURY (err u1008))
(define-constant ERR_PROPOSAL_NOT_RATIFIED (err u1009))
(define-constant ERR_ALREADY_EXECUTED (err u1010))
(define-constant ERR_INVALID_PERCENTAGES (err u1011))
(define-constant ERR_VOTING_PERIOD_ACTIVE (err u1012))
(define-constant ERR_ZERO_SHARES (err u1013))
(define-constant ERR_CLAIM_NOT_AVAILABLE (err u1014))

;; Proposal types
(define-constant PROPOSAL_TYPE_DISTRIBUTION u1)
(define-constant PROPOSAL_TYPE_REINVESTMENT u2)

;; Voting duration in blocks (~7 days at ~10 min/block)
(define-constant VOTING_DURATION u1008)

;; Quorum: minimum percentage of total shares that must vote (50%)
(define-constant QUORUM_THRESHOLD u50)

;; Approval threshold: percentage of votes-for required to pass (60%)
(define-constant APPROVAL_THRESHOLD u60)

;; ========================================
;; Data Variables
;; ========================================

;; Next proposal ID counter
(define-data-var next-proposal-id uint u1)

;; Total shares across all investors
(define-data-var total-shares uint u0)

;; Total investor count
(define-data-var investor-count uint u0)

;; Treasury balance (profits deposited for allocation)
(define-data-var treasury-balance uint u0)

;; Reinvestment pool (funds earmarked for reinvestment)
(define-data-var reinvestment-pool uint u0)

;; Total distributed historically
(define-data-var total-distributed uint u0)

;; Total reinvested historically
(define-data-var total-reinvested uint u0)

;; ========================================
;; Data Maps
;; ========================================

;; Investor registry: principal -> share count
(define-map investors principal uint)

;; Proposal storage
(define-map proposals uint {
    proposer: principal,
    proposal-type: uint,
    title: (string-ascii 64),
    amount: uint,
    distribution-pct: uint,
    reinvestment-pct: uint,
    votes-for: uint,
    votes-against: uint,
    total-votes-cast: uint,
    start-block: uint,
    end-block: uint,
    is-active: bool,
    is-executed: bool,
    is-ratified: bool
})

;; Vote tracking: {proposal-id, voter} -> vote (true = for, false = against)
(define-map votes {proposal-id: uint, voter: principal} bool)

;; Claimable distributions per investor per proposal
(define-map claimable-distributions {proposal-id: uint, investor: principal} uint)

;; Whether an investor has claimed for a given proposal
(define-map distribution-claimed {proposal-id: uint, investor: principal} bool)

;; ========================================
;; Private Functions
;; ========================================

;; Check if caller is the contract owner
(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT_OWNER)
)

;; Check if principal is a registered investor
(define-private (is-investor (who principal))
    (is-some (map-get? investors who))
)

;; Get investor shares (defaults to 0)
(define-private (get-investor-shares (who principal))
    (default-to u0 (map-get? investors who))
)

;; Check if a proposal voting period has ended
(define-private (is-voting-ended (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal (>= stacks-block-height (get end-block proposal))
        true
    )
)

;; Calculate share of amount based on investor's proportion of total shares
(define-private (calculate-share (amount uint) (investor-shares uint) (total uint))
    (if (is-eq total u0)
        u0
        (/ (* amount investor-shares) total)
    )
)

;; ========================================
;; Public Functions
;; ========================================

;; --- Admin Functions ---

;; Register a new investor with a given number of shares
(define-public (register-investor (who principal) (shares uint))
    (begin
        (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
        (asserts! (not (is-investor who)) ERR_ALREADY_INVESTOR)
        (asserts! (> shares u0) ERR_ZERO_SHARES)
        (map-set investors who shares)
        (var-set total-shares (+ (var-get total-shares) shares))
        (var-set investor-count (+ (var-get investor-count) u1))
        (ok shares)
    )
)

;; Update investor shares (admin only)
(define-public (update-investor-shares (who principal) (new-shares uint))
    (let (
        (current-shares (get-investor-shares who))
    )
        (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
        (asserts! (is-investor who) ERR_NOT_INVESTOR)
        (asserts! (> new-shares u0) ERR_ZERO_SHARES)
        (map-set investors who new-shares)
        (var-set total-shares (+ (- (var-get total-shares) current-shares) new-shares))
        (ok new-shares)
    )
)

;; Deposit profits into the treasury
(define-public (deposit-profits (amount uint))
    (begin
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set treasury-balance (+ (var-get treasury-balance) amount))
        (ok amount)
    )
)

;; --- Proposal Functions ---

;; Create a profit-sharing proposal
;; distribution-pct + reinvestment-pct must equal 100
(define-public (create-proposal
    (title (string-ascii 64))
    (amount uint)
    (proposal-type uint)
    (distribution-pct uint)
    (reinvestment-pct uint)
)
    (let (
        (proposal-id (var-get next-proposal-id))
        (caller tx-sender)
    )
        (asserts! (is-investor caller) ERR_NOT_INVESTOR)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount (var-get treasury-balance)) ERR_INSUFFICIENT_TREASURY)
        (asserts! (is-eq (+ distribution-pct reinvestment-pct) u100) ERR_INVALID_PERCENTAGES)
        (asserts! (or (is-eq proposal-type PROPOSAL_TYPE_DISTRIBUTION)
                      (is-eq proposal-type PROPOSAL_TYPE_REINVESTMENT)) ERR_INVALID_AMOUNT)

        (map-set proposals proposal-id {
            proposer: caller,
            proposal-type: proposal-type,
            title: title,
            amount: amount,
            distribution-pct: distribution-pct,
            reinvestment-pct: reinvestment-pct,
            votes-for: u0,
            votes-against: u0,
            total-votes-cast: u0,
            start-block: stacks-block-height,
            end-block: (+ stacks-block-height VOTING_DURATION),
            is-active: true,
            is-executed: false,
            is-ratified: false
        })

        (var-set next-proposal-id (+ proposal-id u1))
        (ok proposal-id)
    )
)

;; Cast a vote on a proposal (weighted by shares)
(define-public (vote (proposal-id uint) (vote-for bool))
    (let (
        (caller tx-sender)
        (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
        (voter-shares (get-investor-shares caller))
    )
        (asserts! (is-investor caller) ERR_NOT_INVESTOR)
        (asserts! (get is-active proposal) ERR_PROPOSAL_NOT_ACTIVE)
        (asserts! (< stacks-block-height (get end-block proposal)) ERR_PROPOSAL_EXPIRED)
        (asserts! (is-none (map-get? votes {proposal-id: proposal-id, voter: caller})) ERR_ALREADY_VOTED)

        ;; Record the vote
        (map-set votes {proposal-id: proposal-id, voter: caller} vote-for)

        ;; Update proposal tallies with share-weighted votes
        (map-set proposals proposal-id
            (merge proposal {
                votes-for: (if vote-for (+ (get votes-for proposal) voter-shares) (get votes-for proposal)),
                votes-against: (if (not vote-for) (+ (get votes-against proposal) voter-shares) (get votes-against proposal)),
                total-votes-cast: (+ (get total-votes-cast proposal) voter-shares)
            })
        )

        (ok vote-for)
    )
)

;; Ratify a proposal after voting ends (anyone can trigger finalization)
(define-public (ratify-proposal (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
        (total-supply (var-get total-shares))
        (quorum-met (>= (* (get total-votes-cast proposal) u100) (* total-supply QUORUM_THRESHOLD)))
        (approval-met (>= (* (get votes-for proposal) u100) (* (get total-votes-cast proposal) APPROVAL_THRESHOLD)))
        (passed (and quorum-met approval-met))
    )
        (asserts! (get is-active proposal) ERR_PROPOSAL_NOT_ACTIVE)
        (asserts! (>= stacks-block-height (get end-block proposal)) ERR_VOTING_PERIOD_ACTIVE)

        ;; Mark proposal with outcome
        (map-set proposals proposal-id
            (merge proposal {
                is-active: false,
                is-ratified: passed
            })
        )

        (ok passed)
    )
)

;; Execute a ratified proposal - allocate funds for distribution and/or reinvestment
(define-public (execute-proposal (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
        (amount (get amount proposal))
        (dist-amount (/ (* amount (get distribution-pct proposal)) u100))
        (reinvest-amount (- amount dist-amount))
    )
        (asserts! (get is-ratified proposal) ERR_PROPOSAL_NOT_RATIFIED)
        (asserts! (not (get is-executed proposal)) ERR_ALREADY_EXECUTED)
        (asserts! (<= amount (var-get treasury-balance)) ERR_INSUFFICIENT_TREASURY)

        ;; Deduct from treasury
        (var-set treasury-balance (- (var-get treasury-balance) amount))

        ;; Add to reinvestment pool
        (if (> reinvest-amount u0)
            (begin
                (var-set reinvestment-pool (+ (var-get reinvestment-pool) reinvest-amount))
                (var-set total-reinvested (+ (var-get total-reinvested) reinvest-amount))
            )
            false
        )

        ;; Track total distributed
        (if (> dist-amount u0)
            (var-set total-distributed (+ (var-get total-distributed) dist-amount))
            false
        )

        ;; Mark executed
        (map-set proposals proposal-id
            (merge proposal {
                is-executed: true
            })
        )

        (ok {distributed: dist-amount, reinvested: reinvest-amount})
    )
)

;; Allocate claimable distribution for a specific investor on an executed proposal (admin)
(define-public (allocate-distribution (proposal-id uint) (investor principal))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
        (amount (get amount proposal))
        (dist-amount (/ (* amount (get distribution-pct proposal)) u100))
        (inv-shares (get-investor-shares investor))
        (inv-share (calculate-share dist-amount inv-shares (var-get total-shares)))
    )
        (asserts! (get is-executed proposal) ERR_ALREADY_EXECUTED)
        (asserts! (is-investor investor) ERR_NOT_INVESTOR)
        (asserts! (> inv-share u0) ERR_INVALID_AMOUNT)

        (map-set claimable-distributions {proposal-id: proposal-id, investor: investor} inv-share)
        (ok inv-share)
    )
)

;; Investor claims their distribution from an executed proposal
(define-public (claim-distribution (proposal-id uint))
    (let (
        (caller tx-sender)
        (claimable (unwrap! (map-get? claimable-distributions {proposal-id: proposal-id, investor: caller}) ERR_CLAIM_NOT_AVAILABLE))
        (already-claimed (default-to false (map-get? distribution-claimed {proposal-id: proposal-id, investor: caller})))
    )
        (asserts! (not already-claimed) ERR_ALREADY_EXECUTED)
        (asserts! (> claimable u0) ERR_INVALID_AMOUNT)

        ;; Transfer STX to investor
        (try! (as-contract (stx-transfer? claimable tx-sender caller)))

        ;; Mark as claimed
        (map-set distribution-claimed {proposal-id: proposal-id, investor: caller} true)

        (ok claimable)
    )
)

;; Withdraw from reinvestment pool (admin only, for actual reinvestment use)
(define-public (withdraw-reinvestment (amount uint) (recipient principal))
    (begin
        (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount (var-get reinvestment-pool)) ERR_INSUFFICIENT_TREASURY)

        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
        (var-set reinvestment-pool (- (var-get reinvestment-pool) amount))
        (ok amount)
    )
)

;; ========================================
;; Read-Only Functions
;; ========================================

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id)
)

;; Get investor share count
(define-read-only (get-shares (who principal))
    (map-get? investors who)
)

;; Get treasury balance
(define-read-only (get-treasury-balance)
    (var-get treasury-balance)
)

;; Get reinvestment pool balance
(define-read-only (get-reinvestment-pool)
    (var-get reinvestment-pool)
)

;; Get total shares
(define-read-only (get-total-shares)
    (var-get total-shares)
)

;; Get investor count
(define-read-only (get-investor-count)
    (var-get investor-count)
)

;; Get vote record
(define-read-only (get-vote (proposal-id uint) (voter principal))
    (map-get? votes {proposal-id: proposal-id, voter: voter})
)

;; Check if investor has claimed distribution
(define-read-only (get-claim-status (proposal-id uint) (investor principal))
    (default-to false (map-get? distribution-claimed {proposal-id: proposal-id, investor: investor}))
)

;; Get claimable amount for an investor on a proposal
(define-read-only (get-claimable (proposal-id uint) (investor principal))
    (default-to u0 (map-get? claimable-distributions {proposal-id: proposal-id, investor: investor}))
)

;; Get next proposal ID
(define-read-only (get-next-proposal-id)
    (var-get next-proposal-id)
)

;; Get protocol summary stats
(define-read-only (get-protocol-stats)
    {
        treasury: (var-get treasury-balance),
        reinvestment-pool: (var-get reinvestment-pool),
        total-distributed: (var-get total-distributed),
        total-reinvested: (var-get total-reinvested),
        total-shares: (var-get total-shares),
        investor-count: (var-get investor-count),
        proposals-created: (- (var-get next-proposal-id) u1)
    }
)

;; Check if a proposal passed quorum and approval thresholds
(define-read-only (get-proposal-outcome (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (let (
                (total-supply (var-get total-shares))
                (quorum-met (>= (* (get total-votes-cast proposal) u100) (* total-supply QUORUM_THRESHOLD)))
                (approval-met (>= (* (get votes-for proposal) u100) (* (get total-votes-cast proposal) APPROVAL_THRESHOLD)))
            )
                (ok {
                    quorum-met: quorum-met,
                    approval-met: approval-met,
                    passed: (and quorum-met approval-met),
                    votes-for: (get votes-for proposal),
                    votes-against: (get votes-against proposal),
                    total-votes-cast: (get total-votes-cast proposal),
                    is-ratified: (get is-ratified proposal),
                    is-executed: (get is-executed proposal)
                })
            )
        (err u0)
    )
)
