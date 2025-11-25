;; Peer-Funded Research DAO Smart Contract
;; A decentralized autonomous organization (DAO) that enables researchers to collaborate on peer-reviewed projects,
;; submit academic work to the community, vote on funding proposals, and earn reputation through contributions.
;; The platform uses token-weighted governance where members stake STX to gain voting power, submit proposals for
;; community funding, publish research papers with peer reviews, and earn reputation points for successful contributions.

;; CONTRACT CONSTANTS AND CONFIGURATION

;; Contract deployment owner
(define-constant deployment-owner tx-sender)

;; Error codes - access control
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-MEMBER-NOT-FOUND (err u101))
(define-constant ERR-DUPLICATE-MEMBERSHIP (err u102))
(define-constant ERR-INSUFFICIENT-STAKE (err u103))
(define-constant ERR-VOTING-WINDOW-CLOSED (err u104))
(define-constant ERR-MEMBER-ALREADY-VOTED (err u105))
(define-constant ERR-NOT-A-MEMBER (err u106))

;; Error codes - validation
(define-constant ERR-INVALID-DURATION (err u107))
(define-constant ERR-PROPOSAL-INACTIVE (err u108))
(define-constant ERR-INSUFFICIENT-FUNDS (err u109))
(define-constant ERR-INVALID-AMOUNT (err u110))
(define-constant ERR-INVALID-RATING (err u111))
(define-constant ERR-INVALID-DATA (err u112))
(define-constant ERR-INVALID-MEMBERS (err u113))

;; Configuration parameters
(define-constant min-stake-amount u1000000)
(define-constant proposal-fee u500000)
(define-constant max-voting-blocks u10080)
(define-constant min-voting-blocks u144)
(define-constant max-funding-cap u100000000000)
(define-constant max-fee-rate u1000)
(define-constant reputation-decay-rate u95)

;; STATE VARIABLES

;; Sequential ID generators
(define-data-var next-member-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var next-paper-id uint u1)
(define-data-var next-project-id uint u1)

;; Platform metrics
(define-data-var total-members uint u0)
(define-data-var treasury-fund uint u0)
(define-data-var fee-percentage uint u50)

;; DATA STRUCTURES

;; Storage for member profiles with activity tracking
(define-map members
    { id: uint }
    {
        wallet: principal,
        staked-amount: uint,
        reputation: uint,
        joined-at: uint,
        is-active: bool,
        proposals-created: uint,
        votes-cast: uint,
        papers-published: uint
    }
)

;; Index for quick wallet-to-member lookup
(define-map wallet-index
    { wallet: principal }
    { id: uint }
)

;; Funding proposals with governance metadata
(define-map proposals
    { id: uint }
    {
        title: (string-ascii 100),
        description: (string-ascii 500),
        creator-id: uint,
        funding-requested: uint,
        vote-deadline: uint,
        votes-yes: uint,
        votes-no: uint,
        voter-count: uint,
        status: (string-ascii 20),
        created-at: uint,
        category: (string-ascii 50)
    }
)

;; Individual vote records with voting power
(define-map proposal-votes
    { proposal-id: uint, member-id: uint }
    { choice: bool, power: uint }
)

;; Published research papers with metrics
(define-map research-papers
    { id: uint }
    {
        title: (string-ascii 100),
        abstract: (string-ascii 1000),
        author-id: uint,
        contributors: (list 10 uint),
        content-hash: (string-ascii 100),
        review-count: uint,
        average-rating: uint,
        published-at: uint,
        field: (string-ascii 50),
        is-open-access: bool
    }
)

;; Peer review records with ratings
(define-map peer-reviews
    { paper-id: uint, reviewer-id: uint }
    {
        rating: uint,
        review-hash: (string-ascii 100),
        reviewed-at: uint
    }
)

;; Active research collaborations
(define-map research-projects
    { id: uint }
    {
        title: (string-ascii 100),
        description: (string-ascii 500),
        leader-id: uint,
        team-members: (list 20 uint),
        started-at: uint,
        ended-at: (optional uint),
        is-active: (string-ascii 20)
    }
)

;; INPUT VALIDATION FUNCTIONS

;; Validate standard text field
(define-private (validate-text (content (string-ascii 100)))
    (> (len content) u0)
)

;; Validate description field
(define-private (validate-description (content (string-ascii 500)))
    (> (len content) u0)
)

;; Validate long-form content
(define-private (validate-long-content (content (string-ascii 1000)))
    (> (len content) u0)
)

;; Validate content hash format
(define-private (validate-hash (hash (string-ascii 100)))
    (and (> (len hash) u0) (<= (len hash) u100))
)

;; Validate category string
(define-private (validate-category (cat (string-ascii 50)))
    (> (len cat) u0)
)

;; Verify member ID exists
(define-private (member-exists (member-id uint))
    (or (is-eq member-id u0) (< member-id (var-get next-member-id)))
)

;; Validate small contributor list (max 10)
(define-private (validate-contributors (list-data (list 10 uint)))
    (fold check-valid-contributor list-data true)
)

(define-private (check-valid-contributor (mid uint) (is-valid bool))
    (and is-valid (member-exists mid))
)

;; Validate large team member list (max 20)
(define-private (validate-team-members (list-data (list 20 uint)))
    (fold check-valid-team-member list-data true)
)

(define-private (check-valid-team-member (mid uint) (is-valid bool))
    (and is-valid (member-exists mid))
)

;; MEMBERSHIP MANAGEMENT

;; Register new member with initial stake
(define-public (join-as-member (stake-amount uint))
    (let
        (
            (caller tx-sender)
            (new-id (var-get next-member-id))
        )
        (asserts! (>= stake-amount min-stake-amount) ERR-INSUFFICIENT-STAKE)
        (asserts! (is-none (map-get? wallet-index { wallet: caller })) ERR-DUPLICATE-MEMBERSHIP)

        (try! (stx-transfer? stake-amount caller (as-contract tx-sender)))

        (map-set members
            { id: new-id }
            {
                wallet: caller,
                staked-amount: stake-amount,
                reputation: u100,
                joined-at: block-height,
                is-active: true,
                proposals-created: u0,
                votes-cast: u0,
                papers-published: u0
            }
        )

        (map-set wallet-index
            { wallet: caller }
            { id: new-id }
        )

        (var-set next-member-id (+ new-id u1))
        (var-set total-members (+ (var-get total-members) u1))

        (ok new-id)
    )
)

;; Increase member stake for more voting power
(define-public (increase-member-stake (additional-stake uint))
    (let
        (
            (member-lookup (unwrap! (get-member-by-wallet tx-sender) ERR-NOT-A-MEMBER))
            (member-id (get id member-lookup))
            (current-member (unwrap! (map-get? members { id: member-id }) ERR-MEMBER-NOT-FOUND))
        )
        (try! (stx-transfer? additional-stake tx-sender (as-contract tx-sender)))

        (map-set members
            { id: member-id }
            (merge current-member { staked-amount: (+ (get staked-amount current-member) additional-stake) })
        )

        (ok (+ (get staked-amount current-member) additional-stake))
    )
)

;; PROPOSAL MANAGEMENT

;; Submit new funding proposal
(define-public (create-funding-proposal
    (title (string-ascii 100))
    (description (string-ascii 500))
    (amount-requested uint)
    (voting-duration uint)
    (category (string-ascii 50))
)
    (let
        (
            (member-lookup (unwrap! (get-member-by-wallet tx-sender) ERR-NOT-A-MEMBER))
            (member-id (get id member-lookup))
            (new-id (var-get next-proposal-id))
            (deadline (+ block-height voting-duration))
        )
        (asserts! (validate-text title) ERR-INVALID-DATA)
        (asserts! (validate-description description) ERR-INVALID-DATA)
        (asserts! (<= amount-requested max-funding-cap) ERR-INVALID-AMOUNT)
        (asserts! (validate-category category) ERR-INVALID-DATA)
        (asserts! (and (>= voting-duration min-voting-blocks) (<= voting-duration max-voting-blocks)) ERR-INVALID-DURATION)

        (try! (stx-transfer? proposal-fee tx-sender (as-contract tx-sender)))

        (map-set proposals
            { id: new-id }
            {
                title: title,
                description: description,
                creator-id: member-id,
                funding-requested: amount-requested,
                vote-deadline: deadline,
                votes-yes: u0,
                votes-no: u0,
                voter-count: u0,
                status: "active",
                created-at: block-height,
                category: category
            }
        )

        (let
            (
                (creator-member (unwrap! (map-get? members { id: member-id }) ERR-MEMBER-NOT-FOUND))
            )
            (map-set members
                { id: member-id }
                (merge creator-member
                    {
                        proposals-created: (+ (get proposals-created creator-member) u1),
                        reputation: (+ (get reputation creator-member) u10)
                    }
                )
            )
        )

        (var-set treasury-fund (+ (var-get treasury-fund) proposal-fee))
        (var-set next-proposal-id (+ new-id u1))

        (ok new-id)
    )
)

;; Cast weighted vote on proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-yes bool))
    (let
        (
            (member-lookup (unwrap! (get-member-by-wallet tx-sender) ERR-NOT-A-MEMBER))
            (member-id (get id member-lookup))
            (voter-member (unwrap! (map-get? members { id: member-id }) ERR-MEMBER-NOT-FOUND))
        )
        (asserts! (< proposal-id (var-get next-proposal-id)) ERR-MEMBER-NOT-FOUND)

        (let
            (
                (proposal-data (unwrap! (map-get? proposals { id: proposal-id }) ERR-MEMBER-NOT-FOUND))
                (voting-weight (calculate-vote-weight (get staked-amount voter-member) (get reputation voter-member)))
            )
            (asserts! (<= block-height (get vote-deadline proposal-data)) ERR-VOTING-WINDOW-CLOSED)
            (asserts! (is-eq (get status proposal-data) "active") ERR-PROPOSAL-INACTIVE)
            (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, member-id: member-id })) ERR-MEMBER-ALREADY-VOTED)

            (map-set proposal-votes
                { proposal-id: proposal-id, member-id: member-id }
                { choice: vote-yes, power: voting-weight }
            )

            (let
                (
                    (new-yes-votes (if vote-yes (+ (get votes-yes proposal-data) voting-weight) (get votes-yes proposal-data)))
                    (new-no-votes (if (not vote-yes) (+ (get votes-no proposal-data) voting-weight) (get votes-no proposal-data)))
                )
                (map-set proposals
                    { id: proposal-id }
                    (merge proposal-data
                        {
                            votes-yes: new-yes-votes,
                            votes-no: new-no-votes,
                            voter-count: (+ (get voter-count proposal-data) u1)
                        }
                    )
                )
            )

            (map-set members
                { id: member-id }
                (merge voter-member
                    {
                        votes-cast: (+ (get votes-cast voter-member) u1),
                        reputation: (+ (get reputation voter-member) u5)
                    }
                )
            )

            (ok true)
        )
    )
)

;; Execute proposal results after voting ends
(define-public (finalize-proposal (proposal-id uint))
    (let
        (
            (proposal-data (unwrap! (map-get? proposals { id: proposal-id }) ERR-MEMBER-NOT-FOUND))
        )
        (asserts! (> block-height (get vote-deadline proposal-data)) ERR-VOTING-WINDOW-CLOSED)
        (asserts! (is-eq (get status proposal-data) "active") ERR-PROPOSAL-INACTIVE)

        (let
            (
                (total-votes (+ (get votes-yes proposal-data) (get votes-no proposal-data)))
                (pass-threshold (/ (* total-votes u60) u100))
                (did-pass (>= (get votes-yes proposal-data) pass-threshold))
                (final-status (if did-pass "passed" "failed"))
            )
            (map-set proposals
                { id: proposal-id }
                (merge proposal-data { status: final-status })
            )

            (if (and did-pass (> (get funding-requested proposal-data) u0))
                (begin
                    (asserts! (>= (var-get treasury-fund) (get funding-requested proposal-data)) ERR-INSUFFICIENT-FUNDS)
                    (let
                        (
                            (creator-wallet (get wallet (unwrap! (map-get? members { id: (get creator-id proposal-data) }) ERR-MEMBER-NOT-FOUND)))
                        )
                        (try! (as-contract (stx-transfer? (get funding-requested proposal-data) tx-sender creator-wallet)))
                        (var-set treasury-fund (- (var-get treasury-fund) (get funding-requested proposal-data)))
                        (map-set proposals { id: proposal-id } (merge proposal-data { status: "executed" }))
                        (ok true)
                    )
                )
                (ok true)
            )
        )
    )
)

;; RESEARCH PAPER MANAGEMENT

;; Publish research paper
(define-public (publish-paper
    (title (string-ascii 100))
    (abstract (string-ascii 1000))
    (co-authors (list 10 uint))
    (ipfs-hash (string-ascii 100))
    (field (string-ascii 50))
    (is-open bool)
)
    (let
        (
            (member-lookup (unwrap! (get-member-by-wallet tx-sender) ERR-NOT-A-MEMBER))
            (member-id (get id member-lookup))
            (new-id (var-get next-paper-id))
        )
        (asserts! (validate-text title) ERR-INVALID-DATA)
        (asserts! (validate-long-content abstract) ERR-INVALID-DATA)
        (asserts! (validate-hash ipfs-hash) ERR-INVALID-DATA)
        (asserts! (validate-category field) ERR-INVALID-DATA)
        (asserts! (validate-contributors co-authors) ERR-INVALID-MEMBERS)

        (map-set research-papers
            { id: new-id }
            {
                title: title,
                abstract: abstract,
                author-id: member-id,
                contributors: co-authors,
                content-hash: ipfs-hash,
                review-count: u0,
                average-rating: u0,
                published-at: block-height,
                field: field,
                is-open-access: is-open
            }
        )

        (let
            (
                (author-member (unwrap! (map-get? members { id: member-id }) ERR-MEMBER-NOT-FOUND))
            )
            (map-set members
                { id: member-id }
                (merge author-member
                    {
                        papers-published: (+ (get papers-published author-member) u1),
                        reputation: (+ (get reputation author-member) u25)
                    }
                )
            )
        )

        (var-set next-paper-id (+ new-id u1))

        (ok new-id)
    )
)

;; Submit peer review for paper
(define-public (review-paper
    (paper-id uint)
    (rating uint)
    (review-hash (string-ascii 100))
)
    (let
        (
            (member-lookup (unwrap! (get-member-by-wallet tx-sender) ERR-NOT-A-MEMBER))
            (member-id (get id member-lookup))
        )
        (asserts! (and (>= rating u1) (<= rating u10)) ERR-INVALID-RATING)
        (asserts! (< paper-id (var-get next-paper-id)) ERR-MEMBER-NOT-FOUND)
        (asserts! (validate-hash review-hash) ERR-INVALID-DATA)

        (let
            (
                (paper-data (unwrap! (map-get? research-papers { id: paper-id }) ERR-MEMBER-NOT-FOUND))
            )
            (asserts! (not (is-eq member-id (get author-id paper-data))) ERR-UNAUTHORIZED-ACCESS)

            (map-set peer-reviews
                { paper-id: paper-id, reviewer-id: member-id }
                {
                    rating: rating,
                    review-hash: review-hash,
                    reviewed-at: block-height
                }
            )

            (let
                (
                    (current-reviews (get review-count paper-data))
                    (current-avg (get average-rating paper-data))
                    (new-avg (/ (+ (* current-avg current-reviews) rating) (+ current-reviews u1)))
                )
                (map-set research-papers
                    { id: paper-id }
                    (merge paper-data
                        {
                            review-count: (+ current-reviews u1),
                            average-rating: new-avg
                        }
                    )
                )
            )

            (let
                (
                    (reviewer-member (unwrap! (map-get? members { id: member-id }) ERR-MEMBER-NOT-FOUND))
                )
                (map-set members
                    { id: member-id }
                    (merge reviewer-member { reputation: (+ (get reputation reviewer-member) u15) })
                )
            )

            (ok true)
        )
    )
)

;; COLLABORATION MANAGEMENT

;; Create research collaboration project
(define-public (start-collaboration
    (title (string-ascii 100))
    (description (string-ascii 500))
    (team-members (list 20 uint))
)
    (let
        (
            (member-lookup (unwrap! (get-member-by-wallet tx-sender) ERR-NOT-A-MEMBER))
            (member-id (get id member-lookup))
            (new-id (var-get next-project-id))
        )
        (asserts! (validate-text title) ERR-INVALID-DATA)
        (asserts! (validate-description description) ERR-INVALID-DATA)
        (asserts! (validate-team-members team-members) ERR-INVALID-MEMBERS)

        (map-set research-projects
            { id: new-id }
            {
                title: title,
                description: description,
                leader-id: member-id,
                team-members: team-members,
                started-at: block-height,
                ended-at: none,
                is-active: "active"
            }
        )

        (var-set next-project-id (+ new-id u1))
        (ok new-id)
    )
)

;; TREASURY MANAGEMENT

;; Deposit funds into treasury
(define-public (deposit-to-treasury)
    (let
        (
            (deposit-amount (stx-get-balance tx-sender))
        )
        (try! (stx-transfer? deposit-amount tx-sender (as-contract tx-sender)))
        (var-set treasury-fund (+ (var-get treasury-fund) deposit-amount))
        (ok deposit-amount)
    )
)

;; Update platform fee - owner only
(define-public (update-fee-rate (new-rate uint))
    (let
        (
            (validated-rate new-rate)
        )
        (asserts! (is-eq tx-sender deployment-owner) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (<= validated-rate max-fee-rate) ERR-INVALID-AMOUNT)
        (var-set fee-percentage validated-rate)
        (ok true)
    )
)

;; UTILITY FUNCTIONS

;; Calculate voting power from stake and reputation
(define-private (calculate-vote-weight (stake uint) (reputation uint))
    (+
        (/ stake u100000)
        (/ reputation u10)
    )
)

;; Get member by wallet address
(define-private (get-member-by-wallet (wallet principal))
    (map-get? wallet-index { wallet: wallet })
)

;; READ-ONLY QUERIES

;; Query member profile by ID
(define-read-only (get-member (member-id uint))
    (map-get? members { id: member-id })
)

;; Query member by principal address
(define-read-only (get-member-by-principal (address principal))
    (match (map-get? wallet-index { wallet: address })
        member-ref (map-get? members { id: (get id member-ref) })
        none
    )
)

;; Query proposal by ID
(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals { id: proposal-id })
)

;; Query research paper by ID
(define-read-only (get-paper (paper-id uint))
    (map-get? research-papers { id: paper-id })
)

;; Query collaboration project by ID
(define-read-only (get-project (project-id uint))
    (map-get? research-projects { id: project-id })
)

;; Query vote record
(define-read-only (get-vote-record (proposal-id uint) (member-id uint))
    (map-get? proposal-votes { proposal-id: proposal-id, member-id: member-id })
)

;; Query peer review record
(define-read-only (get-review-record (paper-id uint) (reviewer-id uint))
    (map-get? peer-reviews { paper-id: paper-id, reviewer-id: reviewer-id })
)

;; Query current treasury balance
(define-read-only (get-treasury-balance)
    (var-get treasury-fund)
)

;; Query platform statistics
(define-read-only (get-platform-stats)
    {
        active-members: (var-get total-members),
        treasury-balance: (var-get treasury-fund),
        total-proposals: (var-get next-proposal-id),
        total-papers: (var-get next-paper-id),
        current-fee-rate: (var-get fee-percentage)
    }
)

;; Check if wallet is member
(define-read-only (is-member (wallet principal))
    (is-some (map-get? wallet-index { wallet: wallet }))
)