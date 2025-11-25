;; Collaborative Research DAO Smart Contract
;; A decentralized autonomous organization for academic collaboration, peer-reviewed research,
;; and community-governed funding. Members stake tokens to participate in governance,
;; submit research papers for peer review, create collaborative projects, and vote on
;; funding proposals. The platform rewards contributions with reputation points that
;; influence voting power and community standing.

;; Contract ownership
(define-constant contract-owner tx-sender)

;; Error codes for access control and validation
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-RESOURCE-NOT-FOUND (err u101))
(define-constant ERR-DUPLICATE-ENTRY (err u102))
(define-constant ERR-INSUFFICIENT-STAKE-AMOUNT (err u103))
(define-constant ERR-VOTING-PERIOD-ENDED (err u104))
(define-constant ERR-DUPLICATE-VOTE (err u105))
(define-constant ERR-MEMBERSHIP-REQUIRED (err u106))
(define-constant ERR-INVALID-DURATION (err u107))
(define-constant ERR-PROPOSAL-NOT-ACTIVE (err u108))
(define-constant ERR-INSUFFICIENT-TREASURY-FUNDS (err u109))
(define-constant ERR-MEMBERSHIP-EXISTS (err u110))
(define-constant ERR-INVALID-RATING-VALUE (err u111))
(define-constant ERR-INVALID-INPUT (err u112))
(define-constant ERR-INVALID-MEMBER-LIST (err u113))

;; Platform configuration constants
(define-constant minimum-membership-stake u1000000)
(define-constant proposal-submission-fee u500000)
(define-constant maximum-voting-duration u10080)
(define-constant minimum-voting-duration u144)
(define-constant reputation-decay-percentage u95)
(define-constant maximum-funding-amount u100000000000)
(define-constant maximum-fee-percentage u1000)

;; Sequential identifiers for platform entities
(define-data-var next-available-member-id uint u1)
(define-data-var next-available-proposal-id uint u1)
(define-data-var next-available-research-id uint u1)
(define-data-var next-available-collaboration-id uint u1)

;; Platform financial and operational metrics
(define-data-var accumulated-treasury-balance uint u0)
(define-data-var registered-member-count uint u0)
(define-data-var operational-fee-percentage uint u50)

;; Member profile storage with comprehensive activity tracking
(define-map member-profiles 
    { member-id: uint }
    {
        wallet-address: principal,
        staked-token-amount: uint,
        reputation-score: uint,
        registration-block-height: uint,
        account-active-status: bool,
        submitted-proposal-count: uint,
        participated-vote-count: uint,
        research-submission-count: uint
    }
)

;; Reverse lookup mapping for member identification
(define-map address-to-member-mapping 
    { wallet-address: principal }
    { member-id: uint }
)

;; Governance proposal data structure with detailed metadata
(define-map governance-proposals
    { proposal-id: uint }
    {
        proposal-title: (string-ascii 100),
        proposal-description: (string-ascii 500),
        proposer-member-id: uint,
        requested-funding-amount: uint,
        voting-deadline-block: uint,
        affirmative-vote-weight: uint,
        negative-vote-weight: uint,
        participant-voter-count: uint,
        current-proposal-status: (string-ascii 20),
        submission-block-height: uint,
        proposal-category: (string-ascii 50)
    }
)

;; Individual vote records with weighted voting mechanism
(define-map proposal-vote-records
    { proposal-id: uint, member-id: uint }
    { vote-direction: bool, calculated-vote-weight: uint }
)

;; Academic paper repository with peer review metrics
(define-map published-research-papers
    { research-paper-id: uint }
    {
        paper-title: (string-ascii 100),
        paper-abstract: (string-ascii 1000),
        primary-author-id: uint,
        contributing-author-ids: (list 10 uint),
        distributed-storage-hash: (string-ascii 100),
        received-review-count: uint,
        aggregated-rating-score: uint,
        publication-block-height: uint,
        research-category: (string-ascii 50),
        open-access-flag: bool
    }
)

;; Peer review submissions with quality ratings
(define-map academic-peer-reviews
    { research-paper-id: uint, reviewer-member-id: uint }
    {
        quality-rating: uint,
        review-content-hash: (string-ascii 100),
        review-submission-block: uint
    }
)

;; Collaborative project management structure
(define-map research-collaborations
    { collaboration-project-id: uint }
    {
        project-title: (string-ascii 100),
        project-description: (string-ascii 500),
        project-leader-id: uint,
        collaborator-member-ids: (list 20 uint),
        initiation-block-height: uint,
        completion-block-height: (optional uint),
        collaboration-status: (string-ascii 20)
    }
)

;; Input validation helpers
(define-private (is-valid-string (str (string-ascii 100)))
    (> (len str) u0)
)

(define-private (is-valid-long-string (str (string-ascii 500)))
    (> (len str) u0)
)

(define-private (is-valid-description (str (string-ascii 1000)))
    (> (len str) u0)
)

(define-private (is-valid-hash (hash (string-ascii 100)))
    (and (> (len hash) u0) (<= (len hash) u100))
)

(define-private (is-valid-category (cat (string-ascii 50)))
    (> (len cat) u0)
)

;; Added helper to validate proposal IDs exist in the map before using them
(define-private (proposal-exists (proposal-id uint))
    (is-some (map-get? governance-proposals { proposal-id: proposal-id }))
)

;; Added helper to validate research IDs exist in the map before using them
(define-private (research-exists (research-id uint))
    (is-some (map-get? published-research-papers { research-paper-id: research-id }))
)

;; Validate a single member ID
(define-private (is-valid-member-id (member-id uint))
    (or (is-eq member-id u0) (< member-id (var-get next-available-member-id)))
)

;; Validate list of member IDs (for co-authors - max 10)
(define-private (validate-member-list-10 (members (list 10 uint)))
    (fold check-member-id-10 members true)
)

(define-private (check-member-id-10 (member-id uint) (valid-so-far bool))
    (and valid-so-far (is-valid-member-id member-id))
)

;; Validate list of member IDs (for collaborators - max 20)
(define-private (validate-member-list-20 (members (list 20 uint)))
    (fold check-member-id-20 members true)
)

(define-private (check-member-id-20 (member-id uint) (valid-so-far bool))
    (and valid-so-far (is-valid-member-id member-id))
)

;; Retrieve member by wallet address
(define-private (retrieve-member-by-address (wallet principal))
    (map-get? address-to-member-mapping { wallet-address: wallet })
)

;; Calculate voting weight based on stake and reputation
(define-private (compute-voting-weight (stake uint) (reputation uint))
    (let ((stake-component (/ stake u100000)))
        (+ stake-component (/ reputation u10))
    )
)

;; Member registration with stake requirement
(define-public (register-as-member (stake-amount uint))
    (let 
        (
            (sender-wallet tx-sender)
            (assigned-member-id (var-get next-available-member-id))
        )
        (asserts! (>= stake-amount minimum-membership-stake) ERR-INSUFFICIENT-STAKE-AMOUNT)
        (asserts! (is-none (map-get? address-to-member-mapping { wallet-address: sender-wallet })) ERR-MEMBERSHIP-EXISTS)
        
        (try! (stx-transfer? stake-amount sender-wallet (as-contract tx-sender)))
        
        (map-set member-profiles
            { member-id: assigned-member-id }
            {
                wallet-address: sender-wallet,
                staked-token-amount: stake-amount,
                reputation-score: u100,
                registration-block-height: block-height,
                account-active-status: true,
                submitted-proposal-count: u0,
                participated-vote-count: u0,
                research-submission-count: u0
            }
        )
        
        (map-set address-to-member-mapping
            { wallet-address: sender-wallet }
            { member-id: assigned-member-id }
        )
        
        (var-set next-available-member-id (+ assigned-member-id u1))
        (var-set registered-member-count (+ (var-get registered-member-count) u1))
        
        (ok assigned-member-id)
    )
)

;; Enhance member stake for increased voting power
(define-public (add-additional-stake (additional-stake-amount uint))
    (let 
        (
            (member-lookup (unwrap! (retrieve-member-by-address tx-sender) ERR-MEMBERSHIP-REQUIRED))
            (member-identifier (get member-id member-lookup))
            (member-record (unwrap! (map-get? member-profiles { member-id: member-identifier }) ERR-RESOURCE-NOT-FOUND))
        )
        (try! (stx-transfer? additional-stake-amount tx-sender (as-contract tx-sender)))
        
        (map-set member-profiles
            { member-id: member-identifier }
            (merge member-record { staked-token-amount: (+ (get staked-token-amount member-record) additional-stake-amount) })
        )
        
        (ok (+ (get staked-token-amount member-record) additional-stake-amount))
    )
)

;; Submit governance proposal with funding request
(define-public (submit-governance-proposal 
    (title (string-ascii 100))
    (description (string-ascii 500))
    (funding-amount uint)
    (voting-duration uint)
    (category (string-ascii 50))
)
    (let 
        (
            (member-lookup (unwrap! (retrieve-member-by-address tx-sender) ERR-MEMBERSHIP-REQUIRED))
            (proposer-id (get member-id member-lookup))
            (new-proposal-id (var-get next-available-proposal-id))
            (deadline-block (+ block-height voting-duration))
            (validated-title title)
            (validated-description description)
            (validated-funding funding-amount)
            (validated-category category)
        )
        ;; Input validation
        (asserts! (is-valid-string validated-title) ERR-INVALID-INPUT)
        (asserts! (is-valid-long-string validated-description) ERR-INVALID-INPUT)
        (asserts! (<= validated-funding maximum-funding-amount) ERR-INVALID-INPUT)
        (asserts! (is-valid-category validated-category) ERR-INVALID-INPUT)
        (asserts! (and (>= voting-duration minimum-voting-duration) (<= voting-duration maximum-voting-duration)) ERR-INVALID-DURATION)
        
        (try! (stx-transfer? proposal-submission-fee tx-sender (as-contract tx-sender)))
        
        (map-set governance-proposals
            { proposal-id: new-proposal-id }
            {
                proposal-title: validated-title,
                proposal-description: validated-description,
                proposer-member-id: proposer-id,
                requested-funding-amount: validated-funding,
                voting-deadline-block: deadline-block,
                affirmative-vote-weight: u0,
                negative-vote-weight: u0,
                participant-voter-count: u0,
                current-proposal-status: "active",
                submission-block-height: block-height,
                proposal-category: validated-category
            }
        )
        
        (let ((proposer-record (unwrap! (map-get? member-profiles { member-id: proposer-id }) ERR-RESOURCE-NOT-FOUND)))
            (map-set member-profiles
                { member-id: proposer-id }
                (merge proposer-record 
                    { 
                        submitted-proposal-count: (+ (get submitted-proposal-count proposer-record) u1),
                        reputation-score: (+ (get reputation-score proposer-record) u10)
                    }
                )
            )
        )
        
        (var-set accumulated-treasury-balance (+ (var-get accumulated-treasury-balance) proposal-submission-fee))
        (var-set next-available-proposal-id (+ new-proposal-id u1))
        
        (ok new-proposal-id)
    )
)

;; Cast weighted vote on active proposal
(define-public (cast-proposal-vote (proposal-id uint) (affirmative-vote bool))
    (let 
        (
            (member-lookup (unwrap! (retrieve-member-by-address tx-sender) ERR-MEMBERSHIP-REQUIRED))
            (voter-id (get member-id member-lookup))
            (voter-record (unwrap! (map-get? member-profiles { member-id: voter-id }) ERR-RESOURCE-NOT-FOUND))
            (validated-proposal-id proposal-id)
        )
        ;; Check that proposal exists in the map before using it
        (asserts! (proposal-exists validated-proposal-id) ERR-RESOURCE-NOT-FOUND)
        
        (let 
            (
                (proposal-data (unwrap! (map-get? governance-proposals { proposal-id: validated-proposal-id }) ERR-RESOURCE-NOT-FOUND))
                (weighted-vote-power (compute-voting-weight (get staked-token-amount voter-record) (get reputation-score voter-record)))
            )
            (asserts! (<= block-height (get voting-deadline-block proposal-data)) ERR-VOTING-PERIOD-ENDED)
            (asserts! (is-eq (get current-proposal-status proposal-data) "active") ERR-PROPOSAL-NOT-ACTIVE)
            (asserts! (is-none (map-get? proposal-vote-records { proposal-id: validated-proposal-id, member-id: voter-id })) ERR-DUPLICATE-VOTE)
            
            (map-set proposal-vote-records
                { proposal-id: validated-proposal-id, member-id: voter-id }
                { vote-direction: affirmative-vote, calculated-vote-weight: weighted-vote-power }
            )
            
            (let 
                (
                    (updated-affirmative-weight (if affirmative-vote (+ (get affirmative-vote-weight proposal-data) weighted-vote-power) (get affirmative-vote-weight proposal-data)))
                    (updated-negative-weight (if (not affirmative-vote) (+ (get negative-vote-weight proposal-data) weighted-vote-power) (get negative-vote-weight proposal-data)))
                )
                (map-set governance-proposals
                    { proposal-id: validated-proposal-id }
                    (merge proposal-data 
                        {
                            affirmative-vote-weight: updated-affirmative-weight,
                            negative-vote-weight: updated-negative-weight,
                            participant-voter-count: (+ (get participant-voter-count proposal-data) u1)
                        }
                    )
                )
            )
            
            (map-set member-profiles
                { member-id: voter-id }
                (merge voter-record 
                    {
                        participated-vote-count: (+ (get participated-vote-count voter-record) u1),
                        reputation-score: (+ (get reputation-score voter-record) u5)
                    }
                )
            )
            
            (ok true)
        )
    )
)

;; Execute proposal after voting period concludes
(define-public (execute-proposal-outcome (proposal-id uint))
    (let 
        (
            (validated-proposal-id proposal-id)
        )
        ;; Check that proposal exists in the map before using it
        (asserts! (proposal-exists validated-proposal-id) ERR-RESOURCE-NOT-FOUND)
        
        (let 
            (
                (proposal-data (unwrap! (map-get? governance-proposals { proposal-id: validated-proposal-id }) ERR-RESOURCE-NOT-FOUND))
            )
            (asserts! (> block-height (get voting-deadline-block proposal-data)) ERR-VOTING-PERIOD-ENDED)
            (asserts! (is-eq (get current-proposal-status proposal-data) "active") ERR-PROPOSAL-NOT-ACTIVE)
            
            (let 
                (
                    (combined-vote-weight (+ (get affirmative-vote-weight proposal-data) (get negative-vote-weight proposal-data)))
                    (required-approval-threshold (/ (* combined-vote-weight u60) u100))
                    (final-status (if (>= (get affirmative-vote-weight proposal-data) required-approval-threshold) "passed" "failed"))
                )
                (map-set governance-proposals
                    { proposal-id: validated-proposal-id }
                    (merge proposal-data { current-proposal-status: final-status })
                )
                
                (if (and (is-eq final-status "passed") (> (get requested-funding-amount proposal-data) u0))
                    (begin
                        (asserts! (>= (var-get accumulated-treasury-balance) (get requested-funding-amount proposal-data)) ERR-INSUFFICIENT-TREASURY-FUNDS)
                        (let ((proposer-wallet (get wallet-address (unwrap! (map-get? member-profiles { member-id: (get proposer-member-id proposal-data) }) ERR-RESOURCE-NOT-FOUND))))
                            (try! (as-contract (stx-transfer? (get requested-funding-amount proposal-data) tx-sender proposer-wallet)))
                            (var-set accumulated-treasury-balance (- (var-get accumulated-treasury-balance) (get requested-funding-amount proposal-data)))
                            (map-set governance-proposals { proposal-id: validated-proposal-id } (merge proposal-data { current-proposal-status: "executed" }))
                            (ok true)
                        )
                    )
                    (ok true)
                )
            )
        )
    )
)

;; Publish research paper with IPFS reference
(define-public (publish-research-paper
    (title (string-ascii 100))
    (abstract (string-ascii 1000))
    (co-authors (list 10 uint))
    (ipfs-hash (string-ascii 100))
    (category (string-ascii 50))
    (open-access bool)
)
    (let 
        (
            (member-lookup (unwrap! (retrieve-member-by-address tx-sender) ERR-MEMBERSHIP-REQUIRED))
            (author-id (get member-id member-lookup))
            (new-research-id (var-get next-available-research-id))
            (validated-title title)
            (validated-abstract abstract)
            (validated-hash ipfs-hash)
            (validated-category category)
        )
        ;; Input validation
        (asserts! (is-valid-string validated-title) ERR-INVALID-INPUT)
        (asserts! (is-valid-description validated-abstract) ERR-INVALID-INPUT)
        (asserts! (is-valid-hash validated-hash) ERR-INVALID-INPUT)
        (asserts! (is-valid-category validated-category) ERR-INVALID-INPUT)
        (asserts! (validate-member-list-10 co-authors) ERR-INVALID-MEMBER-LIST)
        
        (let 
            (
                (validated-authors co-authors)
            )
            (map-set published-research-papers
                { research-paper-id: new-research-id }
                {
                    paper-title: validated-title,
                    paper-abstract: validated-abstract,
                    primary-author-id: author-id,
                    contributing-author-ids: validated-authors,
                    distributed-storage-hash: validated-hash,
                    received-review-count: u0,
                    aggregated-rating-score: u0,
                    publication-block-height: block-height,
                    research-category: validated-category,
                    open-access-flag: open-access
                }
            )
            
            (let ((author-record (unwrap! (map-get? member-profiles { member-id: author-id }) ERR-RESOURCE-NOT-FOUND)))
                (map-set member-profiles
                    { member-id: author-id }
                    (merge author-record 
                        {
                            research-submission-count: (+ (get research-submission-count author-record) u1),
                            reputation-score: (+ (get reputation-score author-record) u25)
                        }
                    )
                )
            )
            
            (var-set next-available-research-id (+ new-research-id u1))
            
            (ok new-research-id)
        )
    )
)

;; Submit peer review for published research
(define-public (submit-research-review 
    (research-id uint)
    (rating uint)
    (review-hash (string-ascii 100))
)
    (let 
        (
            (member-lookup (unwrap! (retrieve-member-by-address tx-sender) ERR-MEMBERSHIP-REQUIRED))
            (reviewer-id (get member-id member-lookup))
            (validated-research-id research-id)
            (validated-hash review-hash)
        )
        ;; Input validation
        (asserts! (and (>= rating u1) (<= rating u10)) ERR-INVALID-RATING-VALUE)
        ;; Check that research exists in the map before using it
        (asserts! (research-exists validated-research-id) ERR-RESOURCE-NOT-FOUND)
        (asserts! (is-valid-hash validated-hash) ERR-INVALID-INPUT)
        
        (let 
            (
                (paper-data (unwrap! (map-get? published-research-papers { research-paper-id: validated-research-id }) ERR-RESOURCE-NOT-FOUND))
            )
            (asserts! (not (is-eq reviewer-id (get primary-author-id paper-data))) ERR-UNAUTHORIZED-ACCESS)
            
            (map-set academic-peer-reviews
                { research-paper-id: validated-research-id, reviewer-member-id: reviewer-id }
                {
                    quality-rating: rating,
                    review-content-hash: validated-hash,
                    review-submission-block: block-height
                }
            )
            
            (let ((updated-review-count (+ (get received-review-count paper-data) u1))
                  (updated-rating-total (+ (get aggregated-rating-score paper-data) rating)))
                
                (map-set published-research-papers
                    { research-paper-id: validated-research-id }
                    (merge paper-data 
                        {
                            received-review-count: updated-review-count,
                            aggregated-rating-score: updated-rating-total
                        }
                    )
                )
            )
            
            (let ((reviewer-record (unwrap! (map-get? member-profiles { member-id: reviewer-id }) ERR-RESOURCE-NOT-FOUND)))
                (map-set member-profiles
                    { member-id: reviewer-id }
                    (merge reviewer-record 
                        { reputation-score: (+ (get reputation-score reviewer-record) u15) }
                    )
                )
            )
            
            (ok true)
        )
    )
)

;; Create collaborative research project
(define-public (initiate-research-collaboration
    (project-title (string-ascii 100))
    (project-description (string-ascii 500))
    (collaborators (list 20 uint))
)
    (let 
        (
            (member-lookup (unwrap! (retrieve-member-by-address tx-sender) ERR-MEMBERSHIP-REQUIRED))
            (leader-id (get member-id member-lookup))
            (new-collab-id (var-get next-available-collaboration-id))
            (validated-title project-title)
            (validated-description project-description)
        )
        ;; Input validation
        (asserts! (is-valid-string validated-title) ERR-INVALID-INPUT)
        (asserts! (is-valid-long-string validated-description) ERR-INVALID-INPUT)
        (asserts! (validate-member-list-20 collaborators) ERR-INVALID-MEMBER-LIST)
        
        (map-set research-collaborations
            { collaboration-project-id: new-collab-id }
            {
                project-title: validated-title,
                project-description: validated-description,
                project-leader-id: leader-id,
                collaborator-member-ids: collaborators,
                initiation-block-height: block-height,
                completion-block-height: none,
                collaboration-status: "active"
            }
        )
        
        (var-set next-available-collaboration-id (+ new-collab-id u1))
        
        (ok new-collab-id)
    )
)

;; Helper to validate collaboration IDs exist in the map before using them
(define-private (collaboration-exists (collab-id uint))
    (is-some (map-get? research-collaborations { collaboration-project-id: collab-id }))
)


;; Complete collaboration project
(define-public (complete-collaboration (collab-id uint))
    (let 
        (
            (validated-collab-id collab-id)
        )
        ;; Added validation to check collaboration exists before using it
        (asserts! (collaboration-exists validated-collab-id) ERR-RESOURCE-NOT-FOUND)
        
        (let 
            (
                (collab-data (unwrap! (map-get? research-collaborations { collaboration-project-id: validated-collab-id }) ERR-RESOURCE-NOT-FOUND))
            )
            (asserts! (is-eq tx-sender (get wallet-address (unwrap! (map-get? member-profiles { member-id: (get project-leader-id collab-data) }) ERR-RESOURCE-NOT-FOUND))) ERR-UNAUTHORIZED-ACCESS)
            
            (map-set research-collaborations
                { collaboration-project-id: validated-collab-id }
                (merge collab-data 
                    {
                        completion-block-height: (some block-height),
                        collaboration-status: "completed"
                    }
                )
            )
            
            (ok true)
        )
    )
)

;; Query member profile information
(define-read-only (get-member-profile (member-id uint))
    (map-get? member-profiles { member-id: member-id })
)

;; Query member ID from wallet address
(define-read-only (get-member-id-by-address (wallet principal))
    (map-get? address-to-member-mapping { wallet-address: wallet })
)

;; Query proposal information
(define-read-only (get-proposal-details (proposal-id uint))
    (map-get? governance-proposals { proposal-id: proposal-id })
)

;; Query research paper information
(define-read-only (get-research-paper-details (research-id uint))
    (map-get? published-research-papers { research-paper-id: research-id })
)

;; Query peer review information
(define-read-only (get-peer-review-details (research-id uint) (reviewer-id uint))
    (map-get? academic-peer-reviews { research-paper-id: research-id, reviewer-member-id: reviewer-id })
)

;; Query collaboration project information
(define-read-only (get-collaboration-details (collab-id uint))
    (map-get? research-collaborations { collaboration-project-id: collab-id })
)

;; Get current treasury balance
(define-read-only (get-treasury-balance)
    (ok (var-get accumulated-treasury-balance))
)

;; Get total registered members
(define-read-only (get-total-members)
    (ok (var-get registered-member-count))
)

;; Get current proposal ID counter
(define-read-only (get-next-proposal-id)
    (ok (var-get next-available-proposal-id))
)

;; Get current research ID counter
(define-read-only (get-next-research-id)
    (ok (var-get next-available-research-id))
)