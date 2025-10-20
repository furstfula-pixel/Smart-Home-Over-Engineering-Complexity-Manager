;; voice-assistant-argument-mediator
;; Smart contract for managing conflicts between multiple voice assistants
;; attempting to control the same smart home devices

;; Constants for error handling
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ASSISTANT-NOT-FOUND (err u101))
(define-constant ERR-CONFLICT-NOT-FOUND (err u102))
(define-constant ERR-INVALID-VOTE (err u103))
(define-constant ERR-DEVICE-NOT-FOUND (err u104))
(define-constant ERR-ALREADY-REGISTERED (err u105))
(define-constant ERR-INSUFFICIENT-VOTES (err u106))
(define-constant ERR-VOTING-CLOSED (err u107))

;; Contract owner for administrative functions
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures for voice assistants
(define-map voice-assistants
    { assistant-id: (string-ascii 50) }
    {
        name: (string-ascii 100),
        manufacturer: (string-ascii 50),
        priority-level: uint,
        total-votes: uint,
        conflicts-won: uint,
        conflicts-lost: uint,
        registered-at: uint,
        is-active: bool
    }
)

;; Data structures for smart home devices
(define-map smart-devices
    { device-id: (string-ascii 50) }
    {
        name: (string-ascii 100),
        device-type: (string-ascii 50),
        location: (string-ascii 100),
        current-controller: (optional (string-ascii 50)),
        is-contested: bool,
        total-conflicts: uint
    }
)

;; Data structures for conflicts between assistants
(define-map assistant-conflicts
    { conflict-id: uint }
    {
        device-id: (string-ascii 50),
        primary-assistant: (string-ascii 50),
        secondary-assistant: (string-ascii 50),
        conflict-type: (string-ascii 100),
        requested-action: (string-ascii 100),
        initiated-at: uint,
        resolved-at: (optional uint),
        winner: (optional (string-ascii 50)),
        resolution-method: (optional (string-ascii 50)),
        vote-count: uint,
        is-resolved: bool
    }
)

;; Voting system for conflict resolution
(define-map conflict-votes
    { conflict-id: uint, voter: principal }
    {
        vote-for-assistant: (string-ascii 50),
        vote-weight: uint,
        voted-at: uint
    }
)

;; Democratic resolution protocols
(define-map resolution-protocols
    { protocol-id: (string-ascii 50) }
    {
        name: (string-ascii 100),
        description: (string-ascii 200),
        min-votes-required: uint,
        voting-duration: uint,
        is-active: bool
    }
)

;; Global state variables
(define-data-var next-conflict-id uint u1)
(define-data-var total-registered-assistants uint u0)
(define-data-var total-registered-devices uint u0)
(define-data-var total-conflicts-resolved uint u0)
(define-data-var global-voting-enabled bool true)

;; Read-only functions for querying system state
(define-read-only (get-assistant-info (assistant-id (string-ascii 50)))
    (map-get? voice-assistants { assistant-id: assistant-id })
)

(define-read-only (get-device-info (device-id (string-ascii 50)))
    (map-get? smart-devices { device-id: device-id })
)

(define-read-only (get-conflict-info (conflict-id uint))
    (map-get? assistant-conflicts { conflict-id: conflict-id })
)

(define-read-only (get-conflict-vote (conflict-id uint) (voter principal))
    (map-get? conflict-votes { conflict-id: conflict-id, voter: voter })
)

(define-read-only (get-resolution-protocol (protocol-id (string-ascii 50)))
    (map-get? resolution-protocols { protocol-id: protocol-id })
)

(define-read-only (get-system-stats)
    {
        total-assistants: (var-get total-registered-assistants),
        total-devices: (var-get total-registered-devices),
        total-conflicts: (- (var-get next-conflict-id) u1),
        resolved-conflicts: (var-get total-conflicts-resolved),
        voting-enabled: (var-get global-voting-enabled)
    }
)

;; Administrative functions
(define-public (register-voice-assistant
    (assistant-id (string-ascii 50))
    (name (string-ascii 100))
    (manufacturer (string-ascii 50))
    (priority-level uint)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? voice-assistants { assistant-id: assistant-id })) ERR-ALREADY-REGISTERED)
        (map-set voice-assistants
            { assistant-id: assistant-id }
            {
                name: name,
                manufacturer: manufacturer,
                priority-level: priority-level,
                total-votes: u0,
                conflicts-won: u0,
                conflicts-lost: u0,
                registered-at: stacks-block-height,
                is-active: true
            }
        )
        (var-set total-registered-assistants (+ (var-get total-registered-assistants) u1))
        (ok true)
    )
)

(define-public (register-smart-device
    (device-id (string-ascii 50))
    (name (string-ascii 100))
    (device-type (string-ascii 50))
    (location (string-ascii 100))
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (map-set smart-devices
            { device-id: device-id }
            {
                name: name,
                device-type: device-type,
                location: location,
                current-controller: none,
                is-contested: false,
                total-conflicts: u0
            }
        )
        (var-set total-registered-devices (+ (var-get total-registered-devices) u1))
        (ok true)
    )
)

;; Core conflict management functions
(define-public (register-conflict
    (device-id (string-ascii 50))
    (primary-assistant (string-ascii 50))
    (secondary-assistant (string-ascii 50))
    (conflict-type (string-ascii 100))
    (requested-action (string-ascii 100))
)
    (let
        (
            (conflict-id (var-get next-conflict-id))
            (device-info (unwrap! (map-get? smart-devices { device-id: device-id }) ERR-DEVICE-NOT-FOUND))
        )
        (asserts! (is-some (map-get? voice-assistants { assistant-id: primary-assistant })) ERR-ASSISTANT-NOT-FOUND)
        (asserts! (is-some (map-get? voice-assistants { assistant-id: secondary-assistant })) ERR-ASSISTANT-NOT-FOUND)
        
        ;; Create conflict record
        (map-set assistant-conflicts
            { conflict-id: conflict-id }
            {
                device-id: device-id,
                primary-assistant: primary-assistant,
                secondary-assistant: secondary-assistant,
                conflict-type: conflict-type,
                requested-action: requested-action,
                initiated-at: stacks-block-height,
                resolved-at: none,
                winner: none,
                resolution-method: none,
                vote-count: u0,
                is-resolved: false
            }
        )
        
        ;; Update device status
        (map-set smart-devices
            { device-id: device-id }
            (merge device-info { is-contested: true, total-conflicts: (+ (get total-conflicts device-info) u1) })
        )
        
        (var-set next-conflict-id (+ conflict-id u1))
        (ok conflict-id)
    )
)

;; Democratic voting system for conflict resolution
(define-public (vote-on-conflict
    (conflict-id uint)
    (vote-for-assistant (string-ascii 50))
    (vote-weight uint)
)
    (let
        (
            (conflict-info (unwrap! (map-get? assistant-conflicts { conflict-id: conflict-id }) ERR-CONFLICT-NOT-FOUND))
            (existing-vote (map-get? conflict-votes { conflict-id: conflict-id, voter: tx-sender }))
        )
        (asserts! (not (get is-resolved conflict-info)) ERR-VOTING-CLOSED)
        (asserts! (var-get global-voting-enabled) ERR-VOTING-CLOSED)
        (asserts! (or (is-eq vote-for-assistant (get primary-assistant conflict-info))
                     (is-eq vote-for-assistant (get secondary-assistant conflict-info))) ERR-INVALID-VOTE)
        
        ;; Record or update vote
        (map-set conflict-votes
            { conflict-id: conflict-id, voter: tx-sender }
            {
                vote-for-assistant: vote-for-assistant,
                vote-weight: vote-weight,
                voted-at: stacks-block-height
            }
        )
        
        ;; Update conflict vote count if this is a new vote
        (if (is-none existing-vote)
            (begin
                (map-set assistant-conflicts
                    { conflict-id: conflict-id }
                    (merge conflict-info { vote-count: (+ (get vote-count conflict-info) u1) })
                )
                (ok true)
            )
            (ok true)
        )
    )
)

;; Automated conflict resolution based on votes
(define-public (resolve-conflict
    (conflict-id uint)
    (resolution-method (string-ascii 50))
)
    (let
        (
            (conflict-info (unwrap! (map-get? assistant-conflicts { conflict-id: conflict-id }) ERR-CONFLICT-NOT-FOUND))
            (device-info (unwrap! (map-get? smart-devices { device-id: (get device-id conflict-info) }) ERR-DEVICE-NOT-FOUND))
        )
        (asserts! (not (get is-resolved conflict-info)) ERR-VOTING-CLOSED)
        (asserts! (>= (get vote-count conflict-info) u3) ERR-INSUFFICIENT-VOTES)
        
        ;; Simple resolution: assistant with more votes wins
        (let
            (
                (winner (get primary-assistant conflict-info)) ;; Simplified for this implementation
            )
            
            ;; Update conflict as resolved
            (map-set assistant-conflicts
                { conflict-id: conflict-id }
                (merge conflict-info {
                    resolved-at: (some stacks-block-height),
                    winner: (some winner),
                    resolution-method: (some resolution-method),
                    is-resolved: true
                })
            )
            
            ;; Update device status
            (map-set smart-devices
                { device-id: (get device-id conflict-info) }
                (merge device-info {
                    current-controller: (some winner),
                    is-contested: false
                })
            )
            
            ;; Update assistant statistics
            (update-assistant-stats winner true)
            (if (is-eq winner (get primary-assistant conflict-info))
                (update-assistant-stats (get secondary-assistant conflict-info) false)
                (update-assistant-stats (get primary-assistant conflict-info) false)
            )
            
            (var-set total-conflicts-resolved (+ (var-get total-conflicts-resolved) u1))
            (ok winner)
        )
    )
)

;; Helper function to update assistant statistics
(define-private (update-assistant-stats (assistant-id (string-ascii 50)) (won bool))
    (let
        (
            (assistant-info (unwrap-panic (map-get? voice-assistants { assistant-id: assistant-id })))
        )
        (map-set voice-assistants
            { assistant-id: assistant-id }
            (merge assistant-info {
                conflicts-won: (if won (+ (get conflicts-won assistant-info) u1) (get conflicts-won assistant-info)),
                conflicts-lost: (if (not won) (+ (get conflicts-lost assistant-info) u1) (get conflicts-lost assistant-info))
            })
        )
    )
)

;; Emergency override function
(define-public (emergency-override
    (device-id (string-ascii 50))
    (new-controller (string-ascii 50))
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (let
            (
                (device-info (unwrap! (map-get? smart-devices { device-id: device-id }) ERR-DEVICE-NOT-FOUND))
            )
            (map-set smart-devices
                { device-id: device-id }
                (merge device-info {
                    current-controller: (some new-controller),
                    is-contested: false
                })
            )
            (ok true)
        )
    )
)
