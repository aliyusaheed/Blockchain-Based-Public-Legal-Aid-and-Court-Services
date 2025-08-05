;; Court Scheduling and Case Management Contract
;; Coordinates hearings and tracks case progress

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-INPUT (err u201))
(define-constant ERR-CASE-NOT-FOUND (err u202))
(define-constant ERR-HEARING-NOT-FOUND (err u203))
(define-constant ERR-SCHEDULING-CONFLICT (err u204))
(define-constant ERR-INVALID-STATUS (err u205))

;; Data Variables
(define-data-var next-case-id uint u1)
(define-data-var next-hearing-id uint u1)
(define-data-var court-admin principal CONTRACT-OWNER)

;; Data Maps
(define-map cases
  { case-id: uint }
  {
    plaintiff: principal,
    defendant: principal,
    case-type: (string-ascii 50),
    status: (string-ascii 20),
    created-date: uint,
    last-updated: uint,
    assigned-judge: (optional principal),
    assigned-courtroom: (optional (string-ascii 20))
  }
)

(define-map hearings
  { hearing-id: uint }
  {
    case-id: uint,
    hearing-type: (string-ascii 30),
    scheduled-time: uint,
    courtroom: (string-ascii 20),
    judge: principal,
    status: (string-ascii 20),
    duration-minutes: uint,
    notes: (optional (string-ascii 500))
  }
)

(define-map courtroom-schedule
  { courtroom: (string-ascii 20), time-slot: uint }
  { hearing-id: uint, reserved: bool }
)

(define-map case-hearings
  { case-id: uint }
  { hearing-ids: (list 50 uint) }
)

;; Private Functions
(define-private (is-valid-status (status (string-ascii 20)))
  (or
    (is-eq status "pending")
    (is-eq status "active")
    (is-eq status "scheduled")
    (is-eq status "in-progress")
    (is-eq status "completed")
    (is-eq status "dismissed")
    (is-eq status "postponed")
  )
)

(define-private (is-courtroom-available (courtroom (string-ascii 20)) (time-slot uint))
  (is-none (map-get? courtroom-schedule { courtroom: courtroom, time-slot: time-slot }))
)

(define-private (add-hearing-to-case (case-id uint) (hearing-id uint))
  (let
    (
      (current-hearings (default-to (list) (get hearing-ids (map-get? case-hearings { case-id: case-id }))))
      (updated-hearings (unwrap! (as-max-len? (append current-hearings hearing-id) u50) ERR-INVALID-INPUT))
    )
    (map-set case-hearings { case-id: case-id } { hearing-ids: updated-hearings })
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-case (case-id uint))
  (map-get? cases { case-id: case-id })
)

(define-read-only (get-hearing (hearing-id uint))
  (map-get? hearings { hearing-id: hearing-id })
)

(define-read-only (get-case-hearings (case-id uint))
  (map-get? case-hearings { case-id: case-id })
)

(define-read-only (check-courtroom-availability (courtroom (string-ascii 20)) (time-slot uint))
  (ok (is-courtroom-available courtroom time-slot))
)

(define-read-only (get-courtroom-schedule (courtroom (string-ascii 20)) (time-slot uint))
  (map-get? courtroom-schedule { courtroom: courtroom, time-slot: time-slot })
)

;; Public Functions
(define-public (create-case (defendant principal) (case-type (string-ascii 50)))
  (let
    (
      (case-id (var-get next-case-id))
      (current-height block-height)
    )
    (asserts! (not (is-eq tx-sender defendant)) ERR-INVALID-INPUT)
    (asserts! (> (len case-type) u0) ERR-INVALID-INPUT)

    (map-set cases
      { case-id: case-id }
      {
        plaintiff: tx-sender,
        defendant: defendant,
        case-type: case-type,
        status: "pending",
        created-date: current-height,
        last-updated: current-height,
        assigned-judge: none,
        assigned-courtroom: none
      }
    )

    (var-set next-case-id (+ case-id u1))
    (ok case-id)
  )
)

(define-public (schedule-hearing (case-id uint) (hearing-type (string-ascii 30)) (scheduled-time uint) (courtroom (string-ascii 20)) (judge principal) (duration-minutes uint))
  (let
    (
      (case-data (unwrap! (get-case case-id) ERR-CASE-NOT-FOUND))
      (hearing-id (var-get next-hearing-id))
    )
    (asserts! (is-eq tx-sender (var-get court-admin)) ERR-NOT-AUTHORIZED)
    (asserts! (> scheduled-time block-height) ERR-INVALID-INPUT)
    (asserts! (> duration-minutes u0) ERR-INVALID-INPUT)
    (asserts! (> (len hearing-type) u0) ERR-INVALID-INPUT)
    (asserts! (> (len courtroom) u0) ERR-INVALID-INPUT)
    (asserts! (is-courtroom-available courtroom scheduled-time) ERR-SCHEDULING-CONFLICT)

    ;; Reserve courtroom
    (map-set courtroom-schedule
      { courtroom: courtroom, time-slot: scheduled-time }
      { hearing-id: hearing-id, reserved: true }
    )

    ;; Create hearing
    (map-set hearings
      { hearing-id: hearing-id }
      {
        case-id: case-id,
        hearing-type: hearing-type,
        scheduled-time: scheduled-time,
        courtroom: courtroom,
        judge: judge,
        status: "scheduled",
        duration-minutes: duration-minutes,
        notes: none
      }
    )

    ;; Add hearing to case
    (try! (add-hearing-to-case case-id hearing-id))

    ;; Update case status
    (map-set cases
      { case-id: case-id }
      (merge case-data {
        status: "scheduled",
        last-updated: block-height,
        assigned-judge: (some judge),
        assigned-courtroom: (some courtroom)
      })
    )

    (var-set next-hearing-id (+ hearing-id u1))
    (ok hearing-id)
  )
)

(define-public (update-case-status (case-id uint) (new-status (string-ascii 20)))
  (let
    (
      (case-data (unwrap! (get-case case-id) ERR-CASE-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (var-get court-admin)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-status new-status) ERR-INVALID-STATUS)

    (map-set cases
      { case-id: case-id }
      (merge case-data {
        status: new-status,
        last-updated: block-height
      })
    )

    (ok true)
  )
)

(define-public (update-hearing-status (hearing-id uint) (new-status (string-ascii 20)) (notes (optional (string-ascii 500))))
  (let
    (
      (hearing-data (unwrap! (get-hearing hearing-id) ERR-HEARING-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (var-get court-admin)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-status new-status) ERR-INVALID-STATUS)

    (map-set hearings
      { hearing-id: hearing-id }
      (merge hearing-data {
        status: new-status,
        notes: notes
      })
    )

    (ok true)
  )
)

(define-public (reschedule-hearing (hearing-id uint) (new-time uint) (new-courtroom (string-ascii 20)))
  (let
    (
      (hearing-data (unwrap! (get-hearing hearing-id) ERR-HEARING-NOT-FOUND))
      (old-courtroom (get courtroom hearing-data))
      (old-time (get scheduled-time hearing-data))
    )
    (asserts! (is-eq tx-sender (var-get court-admin)) ERR-NOT-AUTHORIZED)
    (asserts! (> new-time block-height) ERR-INVALID-INPUT)
    (asserts! (is-courtroom-available new-courtroom new-time) ERR-SCHEDULING-CONFLICT)

    ;; Free old slot
    (map-delete courtroom-schedule { courtroom: old-courtroom, time-slot: old-time })

    ;; Reserve new slot
    (map-set courtroom-schedule
      { courtroom: new-courtroom, time-slot: new-time }
      { hearing-id: hearing-id, reserved: true }
    )

    ;; Update hearing
    (map-set hearings
      { hearing-id: hearing-id }
      (merge hearing-data {
        scheduled-time: new-time,
        courtroom: new-courtroom,
        status: "scheduled"
      })
    )

    (ok true)
  )
)

(define-public (set-court-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get court-admin)) ERR-NOT-AUTHORIZED)
    (var-set court-admin new-admin)
    (ok true)
  )
)
