;; Decentralized Proxy Accountability Protocol
;; A trustless system for reporting and resolving disputes related to proxy voting behavior,
;; enabling community-driven accountability through staked dispute reporting and arbitration.
;; Proxies who act maliciously or against voter interests can be challenged with evidence,
;; while maintaining reputation scores to guide future delegation decisions.

(define-constant contract-owner tx-sender)
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-DISPUTE-RECORD-NOT-FOUND (err u101))
(define-constant ERR-DISPUTE-ALREADY-FINALIZED (err u102))
(define-constant ERR-INVALID-DISPUTE-STATE (err u103))
(define-constant ERR-INSUFFICIENT-STAKE-AMOUNT (err u104))
(define-constant ERR-DUPLICATE-DISPUTE-REPORT (err u105))
(define-constant ERR-CANNOT-REPORT-SELF (err u106))
(define-constant ERR-INVALID-PROPOSAL-REFERENCE (err u107))
(define-constant ERR-INVALID-INPUT (err u108))
(define-constant ERR-EMPTY-DESCRIPTION (err u109))
(define-constant ERR-EMPTY-EVIDENCE (err u110))
(define-constant ERR-INVALID-ADDRESS (err u111))

(define-constant minimum-stake-required u1000000)
(define-constant reporter-reward-basis-points u500)

(define-data-var next-dispute-id uint u0)
(define-data-var primary-arbitrator principal contract-owner)

(define-map dispute-records
    { dispute-id: uint }
    {
        reporting-party: principal,
        accused-proxy: principal,
        related-proposal-id: uint,
        dispute-description: (string-utf8 500),
        staked-amount: uint,
        current-status: (string-ascii 20),
        resolution-notes: (string-utf8 500),
        timestamp-created: uint,
        timestamp-resolved: (optional uint),
        resolving-arbitrator: (optional principal)
    }
)

(define-map reporter-tracking
    { reporting-party: principal, accused-proxy: principal, related-proposal-id: uint }
    { associated-dispute-id: uint }
)

(define-map authorized-arbitrators
    { arbitrator-address: principal }
    { active-status: bool, total-assigned-cases: uint }
)

(define-map proxy-accountability-scores
    { proxy-wallet: principal }
    { 
        total-disputes-filed: uint,
        upheld-disputes-count: uint,
        accountability-rating: uint
    }
)

(define-map supporting-evidence-records
    { dispute-id: uint, evidence-sequence: uint }
    { 
        evidence-submitter: principal,
        content-hash: (buff 32),
        evidence-category: (string-ascii 50),
        timestamp-submitted: uint
    }
)

;; Validation helper functions
(define-private (is-valid-proposal-id (proposal-id uint))
    (> proposal-id u0)
)

(define-private (is-non-empty-string-utf8 (text (string-utf8 500)))
    (> (len text) u0)
)

(define-private (is-non-empty-string-ascii (text (string-ascii 50)))
    (> (len text) u0)
)

(define-private (is-non-zero-buffer (buffer-data (buff 32)))
    (not (is-eq buffer-data 0x0000000000000000000000000000000000000000000000000000000000000000))
)

(define-private (is-valid-principal (address principal))
    (not (is-eq address (as-contract tx-sender)))
)

(define-public (submit-proxy-dispute 
    (accused-proxy principal) 
    (related-proposal-id uint) 
    (dispute-description (string-utf8 500))
    (staked-amount uint))
    (let 
        (
            (new-dispute-id (+ (var-get next-dispute-id) u1))
            (current-block-height stacks-block-height)
        )
        ;; Input validation
        (asserts! (is-valid-proposal-id related-proposal-id) ERR-INVALID-PROPOSAL-REFERENCE)
        (asserts! (is-non-empty-string-utf8 dispute-description) ERR-EMPTY-DESCRIPTION)
        (asserts! (>= staked-amount minimum-stake-required) ERR-INSUFFICIENT-STAKE-AMOUNT)
        (asserts! (not (is-eq tx-sender accused-proxy)) ERR-CANNOT-REPORT-SELF)
        (asserts! (is-valid-principal accused-proxy) ERR-INVALID-ADDRESS)
        (asserts! (is-none (map-get? reporter-tracking 
            { reporting-party: tx-sender, accused-proxy: accused-proxy, related-proposal-id: related-proposal-id })) 
            ERR-DUPLICATE-DISPUTE-REPORT)
        
        (try! (stx-transfer? staked-amount tx-sender (as-contract tx-sender)))
        
        (map-set dispute-records
            { dispute-id: new-dispute-id }
            {
                reporting-party: tx-sender,
                accused-proxy: accused-proxy,
                related-proposal-id: related-proposal-id,
                dispute-description: dispute-description,
                staked-amount: staked-amount,
                current-status: "pending",
                resolution-notes: u"",
                timestamp-created: current-block-height,
                timestamp-resolved: none,
                resolving-arbitrator: none
            }
        )
        
        (map-set reporter-tracking
            { reporting-party: tx-sender, accused-proxy: accused-proxy, related-proposal-id: related-proposal-id }
            { associated-dispute-id: new-dispute-id }
        )
        
        (var-set next-dispute-id new-dispute-id)
        
        (print {
            event: "dispute-reported",
            dispute-id: new-dispute-id,
            reporter: tx-sender,
            proxy-address: accused-proxy,
            proposal-id: related-proposal-id,
            stake-amount: staked-amount
        })
        
        (ok new-dispute-id)
    )
)

(define-public (attach-supporting-evidence 
    (dispute-id uint) 
    (content-hash (buff 32)) 
    (evidence-category (string-ascii 50)))
    (let 
        (
            (dispute-info (unwrap! (map-get? dispute-records { dispute-id: dispute-id }) ERR-DISPUTE-RECORD-NOT-FOUND))
            (next-evidence-index (calculate-next-evidence-index dispute-id))
        )
        ;; Input validation
        (asserts! (> dispute-id u0) ERR-INVALID-INPUT)
        (asserts! (is-non-zero-buffer content-hash) ERR-EMPTY-EVIDENCE)
        (asserts! (is-non-empty-string-ascii evidence-category) ERR-EMPTY-EVIDENCE)
        (asserts! (is-eq (get current-status dispute-info) "pending") ERR-DISPUTE-ALREADY-FINALIZED)
        
        (map-set supporting-evidence-records
            { dispute-id: dispute-id, evidence-sequence: next-evidence-index }
            {
                evidence-submitter: tx-sender,
                content-hash: content-hash,
                evidence-category: evidence-category,
                timestamp-submitted: stacks-block-height
            }
        )
        
        (print {
            event: "evidence-added",
            dispute-id: dispute-id,
            submitter: tx-sender,
            evidence-index: next-evidence-index,
            evidence-type: evidence-category
        })
        
        (ok next-evidence-index)
    )
)

(define-public (finalize-dispute-resolution 
    (dispute-id uint) 
    (dispute-is-valid bool) 
    (resolution-notes (string-utf8 500)))
    (let 
        (
            (dispute-info (unwrap! (map-get? dispute-records { dispute-id: dispute-id }) ERR-DISPUTE-RECORD-NOT-FOUND))
            (current-block-height stacks-block-height)
        )
        ;; Input validation
        (asserts! (> dispute-id u0) ERR-INVALID-INPUT)
        (asserts! (is-non-empty-string-utf8 resolution-notes) ERR-EMPTY-DESCRIPTION)
        
        (asserts! (or 
            (is-eq tx-sender (var-get primary-arbitrator))
            (default-to false (get active-status (map-get? authorized-arbitrators { arbitrator-address: tx-sender }))))
            ERR-UNAUTHORIZED-ACCESS)
        
        (asserts! (is-eq (get current-status dispute-info) "pending") ERR-DISPUTE-ALREADY-FINALIZED)
        
        (begin
            (map-set dispute-records
                { dispute-id: dispute-id }
                (merge dispute-info {
                    current-status: (if dispute-is-valid "resolved-valid" "resolved-invalid"),
                    resolution-notes: resolution-notes,
                    timestamp-resolved: (some current-block-height),
                    resolving-arbitrator: (some tx-sender)
                })
            )
            
            (print {
                event: "dispute-resolved",
                dispute-id: dispute-id,
                is-valid: dispute-is-valid,
                resolver: tx-sender,
                resolution-reason: resolution-notes
            })
            
            (ok true)
        )
    )
)

(define-public (update-primary-arbitrator (new-arbitrator-address principal))
    (begin
        ;; Input validation
        (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-valid-principal new-arbitrator-address) ERR-INVALID-ADDRESS)
        (asserts! (not (is-eq new-arbitrator-address contract-owner)) ERR-INVALID-ADDRESS)
        
        (var-set primary-arbitrator new-arbitrator-address)
        (ok true)
    )
)

(define-private (process-validated-dispute (dispute-info { reporting-party: principal, accused-proxy: principal, related-proposal-id: uint, dispute-description: (string-utf8 500), staked-amount: uint, current-status: (string-ascii 20), resolution-notes: (string-utf8 500), timestamp-created: uint, timestamp-resolved: (optional uint), resolving-arbitrator: (optional principal) }))
    (let 
        (
            (original-stake (get staked-amount dispute-info))
            (reporter-address (get reporting-party dispute-info))
            (calculated-reward (/ (* original-stake reporter-reward-basis-points) u10000))
        )
        (try! (as-contract (stx-transfer? (+ original-stake calculated-reward) tx-sender reporter-address)))
        (ok true)
    )
)

(define-private (process-invalidated-dispute (dispute-info { reporting-party: principal, accused-proxy: principal, related-proposal-id: uint, dispute-description: (string-utf8 500), staked-amount: uint, current-status: (string-ascii 20), resolution-notes: (string-utf8 500), timestamp-created: uint, timestamp-resolved: (optional uint), resolving-arbitrator: (optional principal) }))
    (let 
        (
            (forfeited-stake (get staked-amount dispute-info))
        )
        (ok true)
    )
)

(define-private (recalculate-proxy-reputation (proxy-wallet principal) (disputes-increment uint) (validated-increment uint))
    (let 
        (
            (existing-reputation (default-to 
                { total-disputes-filed: u0, upheld-disputes-count: u0, accountability-rating: u1000 }
                (map-get? proxy-accountability-scores { proxy-wallet: proxy-wallet })
            ))
            (updated-total-disputes (+ (get total-disputes-filed existing-reputation) disputes-increment))
            (updated-validated-disputes (+ (get upheld-disputes-count existing-reputation) validated-increment))
            (recalculated-score (if (> updated-total-disputes u0)
                (- u1000 (/ (* updated-validated-disputes u1000) updated-total-disputes))
                u1000
            ))
        )
        (map-set proxy-accountability-scores
            { proxy-wallet: proxy-wallet }
            {
                total-disputes-filed: updated-total-disputes,
                upheld-disputes-count: updated-validated-disputes,
                accountability-rating: recalculated-score
            }
        )
        (ok true)
    )
)

(define-private (calculate-next-evidence-index (dispute-id uint))
    (if (is-some (map-get? supporting-evidence-records { dispute-id: dispute-id, evidence-sequence: u0 }))
        (if (is-some (map-get? supporting-evidence-records { dispute-id: dispute-id, evidence-sequence: u1 }))
            (if (is-some (map-get? supporting-evidence-records { dispute-id: dispute-id, evidence-sequence: u2 }))
                (if (is-some (map-get? supporting-evidence-records { dispute-id: dispute-id, evidence-sequence: u3 }))
                    (if (is-some (map-get? supporting-evidence-records { dispute-id: dispute-id, evidence-sequence: u4 }))
                        u5
                        u4)
                    u3)
                u2)
            u1)
        u0)
)

(define-read-only (retrieve-dispute-details (dispute-id uint))
    (map-get? dispute-records { dispute-id: dispute-id })
)

(define-read-only (retrieve-proxy-reputation (proxy-wallet principal))
    (default-to 
        { total-disputes-filed: u0, upheld-disputes-count: u0, accountability-rating: u1000 }
        (map-get? proxy-accountability-scores { proxy-wallet: proxy-wallet })
    )
)

(define-read-only (verify-arbitrator-status (user-address principal))
    (or 
        (is-eq user-address (var-get primary-arbitrator))
        (default-to false (get active-status (map-get? authorized-arbitrators { arbitrator-address: user-address })))
    )
)

(define-read-only (retrieve-evidence-details (dispute-id uint) (evidence-sequence uint))
    (map-get? supporting-evidence-records { dispute-id: dispute-id, evidence-sequence: evidence-sequence })
)

(define-read-only (get-total-disputes-count)
    (var-get next-dispute-id)
)

(define-read-only (check-existing-dispute-report (reporting-party principal) (accused-proxy principal) (related-proposal-id uint))
    (is-some (map-get? reporter-tracking { reporting-party: reporting-party, accused-proxy: accused-proxy, related-proposal-id: related-proposal-id }))
)

(define-read-only (get-contract-stx-balance)
    (stx-get-balance (as-contract tx-sender))
)