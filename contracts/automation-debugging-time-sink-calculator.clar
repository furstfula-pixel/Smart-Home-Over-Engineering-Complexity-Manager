;; automation-debugging-time-sink-calculator
;; Smart contract for tracking and analyzing time spent debugging smart home automation
;; vs. time saved by automation systems

;; Constants for error handling
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-TIME (err u201))
(define-constant ERR-SESSION-NOT-FOUND (err u202))
(define-constant ERR-SYSTEM-NOT-FOUND (err u203))
(define-constant ERR-INVALID-PARAMETERS (err u204))
(define-constant ERR-ALREADY-EXISTS (err u205))
(define-constant ERR-CALCULATION-ERROR (err u206))

;; Contract owner for administrative functions
(define-constant CONTRACT-OWNER tx-sender)

;; Time constants (in minutes)
(define-constant MINUTES-PER-HOUR u60)
(define-constant MINUTES-PER-DAY u1440)
(define-constant MINUTES-PER-WEEK u10080)
(define-constant MINUTES-PER-MONTH u43800)

;; Frustration level constants
(define-constant FRUSTRATION-LOW u1)
(define-constant FRUSTRATION-MEDIUM u2)
(define-constant FRUSTRATION-HIGH u3)
(define-constant FRUSTRATION-EXTREME u4)
(define-constant FRUSTRATION-RAGE-QUIT u5)

;; Smart home systems registry
(define-map smart-systems
    { system-id: (string-ascii 50) }
    {
        name: (string-ascii 100),
        system-type: (string-ascii 50),
        complexity-rating: uint,
        manufacturer: (string-ascii 50),
        installation-date: uint,
        total-debugging-time: uint,
        total-debugging-sessions: uint,
        average-session-time: uint,
        total-failures: uint,
        time-supposedly-saved: uint,
        actual-time-wasted: uint,
        roi-percentage: int,
        is-active: bool
    }
)

;; Debugging session records
(define-map debugging-sessions
    { session-id: uint }
    {
        system-id: (string-ascii 50),
        user: principal,
        started-at: uint,
        ended-at: (optional uint),
        duration-minutes: uint,
        issue-description: (string-ascii 200),
        issue-category: (string-ascii 50),
        resolution-status: (string-ascii 50),
        frustration-level: uint,
        tools-used: (string-ascii 100),
        solution-description: (optional (string-ascii 200)),
        would-manual-be-faster: bool,
        estimated-manual-time: uint
    }
)

;; System failure tracking
(define-map system-failures
    { failure-id: uint }
    {
        system-id: (string-ascii 50),
        failure-type: (string-ascii 100),
        occurred-at: uint,
        resolved-at: (optional uint),
        downtime-minutes: uint,
        impact-level: uint,
        root-cause: (optional (string-ascii 200)),
        prevention-possible: bool,
        manual-fallback-time: uint
    }
)

;; User experience metrics
(define-map user-metrics
    { user: principal, month: uint, year: uint }
    {
        total-debugging-time: uint,
        total-sessions: uint,
        average-frustration: uint,
        systems-debugged: uint,
        time-saved-claim: uint,
        actual-time-lost: uint,
        sanity-loss-index: uint,
        considered-returning-to-manual: bool
    }
)

;; Efficiency comparisons
(define-map efficiency-comparisons
    { comparison-id: uint }
    {
        task-description: (string-ascii 200),
        smart-system-time: uint,
        manual-time: uint,
        setup-overhead: uint,
        debugging-overhead: uint,
        total-smart-time: uint,
        efficiency-ratio: uint,
        user-satisfaction: uint,
        would-recommend: bool
    }
)

;; Global state variables
(define-data-var next-session-id uint u1)
(define-data-var next-failure-id uint u1)
(define-data-var next-comparison-id uint u1)
(define-data-var total-registered-systems uint u0)
(define-data-var global-debugging-time uint u0)
(define-data-var global-frustration-index uint u0)
(define-data-var systems-abandoned-count uint u0)

;; Read-only functions for system information
(define-read-only (get-system-info (system-id (string-ascii 50)))
    (map-get? smart-systems { system-id: system-id })
)

(define-read-only (get-debugging-session (session-id uint))
    (map-get? debugging-sessions { session-id: session-id })
)

(define-read-only (get-system-failure (failure-id uint))
    (map-get? system-failures { failure-id: failure-id })
)

(define-read-only (get-user-metrics (user principal) (month uint) (year uint))
    (map-get? user-metrics { user: user, month: month, year: year })
)

(define-read-only (get-efficiency-comparison (comparison-id uint))
    (map-get? efficiency-comparisons { comparison-id: comparison-id })
)

(define-read-only (get-global-stats)
    {
        total-systems: (var-get total-registered-systems),
        total-debugging-time: (var-get global-debugging-time),
        total-sessions: (- (var-get next-session-id) u1),
        average-frustration: (var-get global-frustration-index),
        systems-abandoned: (var-get systems-abandoned-count)
    }
)

;; Administrative functions
(define-public (register-smart-system
    (system-id (string-ascii 50))
    (name (string-ascii 100))
    (system-type (string-ascii 50))
    (complexity-rating uint)
    (manufacturer (string-ascii 50))
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (and (>= complexity-rating u1) (<= complexity-rating u10)) ERR-INVALID-PARAMETERS)
        (asserts! (is-none (map-get? smart-systems { system-id: system-id })) ERR-ALREADY-EXISTS)
        
        (map-set smart-systems
            { system-id: system-id }
            {
                name: name,
                system-type: system-type,
                complexity-rating: complexity-rating,
                manufacturer: manufacturer,
                installation-date: stacks-block-height,
                total-debugging-time: u0,
                total-debugging-sessions: u0,
                average-session-time: u0,
                total-failures: u0,
                time-supposedly-saved: u0,
                actual-time-wasted: u0,
                roi-percentage: 0,
                is-active: true
            }
        )
        
        (var-set total-registered-systems (+ (var-get total-registered-systems) u1))
        (ok true)
    )
)

;; Core debugging session tracking functions
(define-public (log-debugging-session
    (system-id (string-ascii 50))
    (duration-minutes uint)
    (issue-description (string-ascii 200))
    (issue-category (string-ascii 50))
    (frustration-level uint)
    (would-manual-be-faster bool)
    (estimated-manual-time uint)
)
    (let
        (
            (session-id (var-get next-session-id))
            (system-info (unwrap! (map-get? smart-systems { system-id: system-id }) ERR-SYSTEM-NOT-FOUND))
        )
        (asserts! (> duration-minutes u0) ERR-INVALID-TIME)
        (asserts! (and (>= frustration-level FRUSTRATION-LOW) (<= frustration-level FRUSTRATION-RAGE-QUIT)) ERR-INVALID-PARAMETERS)
        
        ;; Create debugging session record
        (map-set debugging-sessions
            { session-id: session-id }
            {
                system-id: system-id,
                user: tx-sender,
                started-at: stacks-block-height,
                ended-at: (some (+ stacks-block-height duration-minutes)),
                duration-minutes: duration-minutes,
                issue-description: issue-description,
                issue-category: issue-category,
                resolution-status: "completed",
                frustration-level: frustration-level,
                tools-used: "various",
                solution-description: none,
                would-manual-be-faster: would-manual-be-faster,
                estimated-manual-time: estimated-manual-time
            }
        )
        
        ;; Update system statistics
        (let
            (
                (new-total-time (+ (get total-debugging-time system-info) duration-minutes))
                (new-session-count (+ (get total-debugging-sessions system-info) u1))
            )
            (map-set smart-systems
                { system-id: system-id }
                (merge system-info {
                    total-debugging-time: new-total-time,
                    total-debugging-sessions: new-session-count,
                    average-session-time: (/ new-total-time new-session-count),
                    actual-time-wasted: (+ (get actual-time-wasted system-info) duration-minutes)
                })
            )
        )
        
        ;; Update global statistics
        (var-set global-debugging-time (+ (var-get global-debugging-time) duration-minutes))
        (var-set next-session-id (+ session-id u1))
        
        (ok session-id)
    )
)

;; System failure tracking
(define-public (log-system-failure
    (system-id (string-ascii 50))
    (failure-type (string-ascii 100))
    (downtime-minutes uint)
    (impact-level uint)
    (manual-fallback-time uint)
)
    (let
        (
            (failure-id (var-get next-failure-id))
            (system-info (unwrap! (map-get? smart-systems { system-id: system-id }) ERR-SYSTEM-NOT-FOUND))
        )
        (asserts! (> downtime-minutes u0) ERR-INVALID-TIME)
        (asserts! (and (>= impact-level u1) (<= impact-level u5)) ERR-INVALID-PARAMETERS)
        
        ;; Create failure record
        (map-set system-failures
            { failure-id: failure-id }
            {
                system-id: system-id,
                failure-type: failure-type,
                occurred-at: stacks-block-height,
                resolved-at: none,
                downtime-minutes: downtime-minutes,
                impact-level: impact-level,
                root-cause: none,
                prevention-possible: false,
                manual-fallback-time: manual-fallback-time
            }
        )
        
        ;; Update system failure count
        (map-set smart-systems
            { system-id: system-id }
            (merge system-info {
                total-failures: (+ (get total-failures system-info) u1),
                actual-time-wasted: (+ (get actual-time-wasted system-info) downtime-minutes)
            })
        )
        
        (var-set next-failure-id (+ failure-id u1))
        (ok failure-id)
    )
)

;; Efficiency comparison analysis
(define-public (create-efficiency-comparison
    (task-description (string-ascii 200))
    (smart-system-time uint)
    (manual-time uint)
    (setup-overhead uint)
    (debugging-overhead uint)
    (user-satisfaction uint)
)
    (let
        (
            (comparison-id (var-get next-comparison-id))
            (total-smart-time (+ smart-system-time setup-overhead debugging-overhead))
        )
        (asserts! (> manual-time u0) ERR-INVALID-TIME)
        (asserts! (> smart-system-time u0) ERR-INVALID-TIME)
        (asserts! (and (>= user-satisfaction u1) (<= user-satisfaction u10)) ERR-INVALID-PARAMETERS)
        
        (map-set efficiency-comparisons
            { comparison-id: comparison-id }
            {
                task-description: task-description,
                smart-system-time: smart-system-time,
                manual-time: manual-time,
                setup-overhead: setup-overhead,
                debugging-overhead: debugging-overhead,
                total-smart-time: total-smart-time,
                efficiency-ratio: (/ (* manual-time u100) total-smart-time),
                user-satisfaction: user-satisfaction,
                would-recommend: (< total-smart-time manual-time)
            }
        )
        
        (var-set next-comparison-id (+ comparison-id u1))
        (ok comparison-id)
    )
)

;; Calculate Return on Investment (ROI)
(define-public (calculate-system-roi (system-id (string-ascii 50)))
    (let
        (
            (system-info (unwrap! (map-get? smart-systems { system-id: system-id }) ERR-SYSTEM-NOT-FOUND))
            (time-saved (get time-supposedly-saved system-info))
            (time-wasted (get actual-time-wasted system-info))
        )
        (let
            (
                (roi-percentage (if (> time-wasted u0)
                    (to-int (- (* (/ time-saved time-wasted) u100) u100))
                    100))
            )
            (map-set smart-systems
                { system-id: system-id }
                (merge system-info { roi-percentage: roi-percentage })
            )
            (ok roi-percentage)
        )
    )
)

;; Generate frustration report
(define-public (generate-frustration-report (user principal) (month uint) (year uint))
    (let
        (
            (existing-metrics (default-to
                {
                    total-debugging-time: u0,
                    total-sessions: u0,
                    average-frustration: u0,
                    systems-debugged: u0,
                    time-saved-claim: u0,
                    actual-time-lost: u0,
                    sanity-loss-index: u0,
                    considered-returning-to-manual: false
                }
                (map-get? user-metrics { user: user, month: month, year: year })
            ))
        )
        ;; This would typically aggregate data from multiple sources
        ;; For this implementation, we'll create a basic report structure
        (map-set user-metrics
            { user: user, month: month, year: year }
            (merge existing-metrics {
                sanity-loss-index: (+ (get sanity-loss-index existing-metrics) u1),
                considered-returning-to-manual: (> (get average-frustration existing-metrics) FRUSTRATION-HIGH)
            })
        )
        (ok true)
    )
)

;; System abandonment tracking
(define-public (mark-system-abandoned (system-id (string-ascii 50)))
    (let
        (
            (system-info (unwrap! (map-get? smart-systems { system-id: system-id }) ERR-SYSTEM-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        (map-set smart-systems
            { system-id: system-id }
            (merge system-info { is-active: false })
        )
        
        (var-set systems-abandoned-count (+ (var-get systems-abandoned-count) u1))
        (ok true)
    )
)

;; Advanced analytics functions
(define-read-only (calculate-efficiency-loss (system-id (string-ascii 50)))
    (match (map-get? smart-systems { system-id: system-id })
        system-info
        (let
            (
                (time-wasted (get actual-time-wasted system-info))
                (time-saved (get time-supposedly-saved system-info))
            )
            (some {
                efficiency-loss-percentage: (if (> time-saved u0)
                    (* (/ time-wasted time-saved) u100)
                    u100),
                net-time-loss: (if (> time-wasted time-saved)
                    (some (- time-wasted time-saved))
                    none),
                recommendation: (if (> time-wasted time-saved)
                    "Consider manual alternative"
                    "System provides net benefit")
            })
        )
        none
    )
)
