;; Fine and Restitution Payment Contract
;; Processes court-ordered payments and tracks compliance

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-INVALID-INPUT (err u401))
(define-constant ERR-FINE-NOT-FOUND (err u402))
(define-constant ERR-PAYMENT-NOT-FOUND (err u403))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u404))
(define-constant ERR-ALREADY-PAID (err u405))
(define-constant ERR-PAYMENT-PLAN-EXISTS (err u406))

(define-constant LATE-FEE-PERCENTAGE u10) ;; 10% late fee
(define-constant GRACE-PERIOD-BLOCKS u1440) ;; ~10 days

;; Data Variables
(define-data-var next-fine-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var payment-admin principal CONTRACT-OWNER)

;; Data Maps
(define-map fines
  { fine-id: uint }
  {
    case-id: uint,
    defendant: principal,
    fine-type: (string-ascii 30),
    original-amount: uint,
    current-amount: uint,
    due-date: uint,
    status: (string-ascii 20),
    created-date: uint,
    last-updated: uint,
    late-fees: uint,
    description: (string-ascii 200)
  }
)

(define-map payments
  { payment-id: uint }
  {
    fine-id: uint,
    payer: principal,
    amount: uint,
    payment-date: uint,
    payment-method: (string-ascii 20),
    transaction-hash: (optional (buff 32)),
    status: (string-ascii 20)
  }
)

(define-map payment-plans
  { fine-id: uint }
  {
    total-installments: uint,
    installment-amount: uint,
    payments-made: uint,
    next-due-date: uint,
    status: (string-ascii 20),
    created-date: uint
  }
)

(define-map defendant-fines
  { defendant: principal }
  { fine-ids: (list 50 uint) }
)

(define-map fine-payments
  { fine-id: uint }
  { payment-ids: (list 100 uint) }
)

;; Private Functions
(define-private (calculate-late-fee (amount uint))
  (/ (* amount LATE-FEE-PERCENTAGE) u100)
)

(define-private (is-payment-overdue (due-date uint))
  (> block-height (+ due-date GRACE-PERIOD-BLOCKS))
)

(define-private (add-fine-to-defendant (defendant principal) (fine-id uint))
  (let
    (
      (current-fines (default-to (list) (get fine-ids (map-get? defendant-fines { defendant: defendant }))))
      (updated-fines (unwrap! (as-max-len? (append current-fines fine-id) u50) ERR-INVALID-INPUT))
    )
    (map-set defendant-fines { defendant: defendant } { fine-ids: updated-fines })
    (ok true)
  )
)

(define-private (add-payment-to-fine (fine-id uint) (payment-id uint))
  (let
    (
      (current-payments (default-to (list) (get payment-ids (map-get? fine-payments { fine-id: fine-id }))))
      (updated-payments (unwrap! (as-max-len? (append current-payments payment-id) u100) ERR-INVALID-INPUT))
    )
    (map-set fine-payments { fine-id: fine-id } { payment-ids: updated-payments })
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-fine (fine-id uint))
  (map-get? fines { fine-id: fine-id })
)

(define-read-only (get-payment (payment-id uint))
  (map-get? payments { payment-id: payment-id })
)

(define-read-only (get-payment-plan (fine-id uint))
  (map-get? payment-plans { fine-id: fine-id })
)

(define-read-only (get-defendant-fines (defendant principal))
  (map-get? defendant-fines { defendant: defendant })
)

(define-read-only (get-fine-payments (fine-id uint))
  (map-get? fine-payments { fine-id: fine-id })
)

(define-read-only (calculate-total-owed (fine-id uint))
  (match (get-fine fine-id)
    fine-data
      (let
        (
          (current-amount (get current-amount fine-data))
          (late-fees (get late-fees fine-data))
          (additional-late-fee (if (is-payment-overdue (get due-date fine-data))
                                 (calculate-late-fee current-amount)
                                 u0))
        )
        (ok (+ current-amount late-fees additional-late-fee))
      )
    (err ERR-FINE-NOT-FOUND)
  )
)

(define-read-only (check-payment-status (fine-id uint))
  (match (get-fine fine-id)
    fine-data (ok (get status fine-data))
    (err ERR-FINE-NOT-FOUND)
  )
)

;; Public Functions
(define-public (create-fine (case-id uint) (defendant principal) (fine-type (string-ascii 30)) (amount uint) (due-date uint) (description (string-ascii 200)))
  (let
    (
      (fine-id (var-get next-fine-id))
    )
    (asserts! (is-eq tx-sender (var-get payment-admin)) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-INPUT)
    (asserts! (> due-date block-height) ERR-INVALID-INPUT)
    (asserts! (> (len fine-type) u0) ERR-INVALID-INPUT)
    (asserts! (> (len description) u0) ERR-INVALID-INPUT)

    (map-set fines
      { fine-id: fine-id }
      {
        case-id: case-id,
        defendant: defendant,
        fine-type: fine-type,
        original-amount: amount,
        current-amount: amount,
        due-date: due-date,
        status: "pending",
        created-date: block-height,
        last-updated: block-height,
        late-fees: u0,
        description: description
      }
    )

    (try! (add-fine-to-defendant defendant fine-id))
    (var-set next-fine-id (+ fine-id u1))
    (ok fine-id)
  )
)

(define-public (make-payment (fine-id uint) (amount uint))
  (let
    (
      (fine-data (unwrap! (get-fine fine-id) ERR-FINE-NOT-FOUND))
      (payment-id (var-get next-payment-id))
      (total-owed (unwrap! (calculate-total-owed fine-id) ERR-FINE-NOT-FOUND))
    )
    (asserts! (> amount u0) ERR-INVALID-INPUT)
    (asserts! (not (is-eq (get status fine-data) "paid")) ERR-ALREADY-PAID)

    ;; Create payment record
    (map-set payments
      { payment-id: payment-id }
      {
        fine-id: fine-id,
        payer: tx-sender,
        amount: amount,
        payment-date: block-height,
        payment-method: "stx-transfer",
        transaction-hash: none,
        status: "completed"
      }
    )

    ;; Update fine
    (let
      (
        (new-amount (if (>= amount total-owed) u0 (- total-owed amount)))
        (new-status (if (>= amount total-owed) "paid" "partial"))
      )
      (map-set fines
        { fine-id: fine-id }
        (merge fine-data {
          current-amount: new-amount,
          status: new-status,
          last-updated: block-height
        })
      )
    )

    (try! (add-payment-to-fine fine-id payment-id))
    (var-set next-payment-id (+ payment-id u1))
    (ok payment-id)
  )
)

(define-public (create-payment-plan (fine-id uint) (installments uint) (installment-amount uint))
  (let
    (
      (fine-data (unwrap! (get-fine fine-id) ERR-FINE-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get defendant fine-data)) ERR-NOT-AUTHORIZED)
    (asserts! (> installments u1) ERR-INVALID-INPUT)
    (asserts! (> installment-amount u0) ERR-INVALID-INPUT)
    (asserts! (is-none (map-get? payment-plans { fine-id: fine-id })) ERR-PAYMENT-PLAN-EXISTS)
    (asserts! (not (is-eq (get status fine-data) "paid")) ERR-ALREADY-PAID)

    (map-set payment-plans
      { fine-id: fine-id }
      {
        total-installments: installments,
        installment-amount: installment-amount,
        payments-made: u0,
        next-due-date: (+ block-height u1440), ;; ~10 days from now
        status: "active",
        created-date: block-height
      }
    )

    ;; Update fine status
    (map-set fines
      { fine-id: fine-id }
      (merge fine-data {
        status: "payment-plan",
        last-updated: block-height
      })
    )

    (ok true)
  )
)

(define-public (make-installment-payment (fine-id uint))
  (let
    (
      (fine-data (unwrap! (get-fine fine-id) ERR-FINE-NOT-FOUND))
      (plan-data (unwrap! (get-payment-plan fine-id) ERR-PAYMENT-NOT-FOUND))
      (installment-amount (get installment-amount plan-data))
    )
    (asserts! (is-eq tx-sender (get defendant fine-data)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status plan-data) "active") ERR-INVALID-INPUT)

    ;; Make payment
    (try! (make-payment fine-id installment-amount))

    ;; Update payment plan
    (let
      (
        (payments-made (+ (get payments-made plan-data) u1))
        (plan-complete (>= payments-made (get total-installments plan-data)))
        (new-status (if plan-complete "completed" "active"))
        (next-due (if plan-complete u0 (+ block-height u1440)))
      )
      (map-set payment-plans
        { fine-id: fine-id }
        (merge plan-data {
          payments-made: payments-made,
          next-due-date: next-due,
          status: new-status
        })
      )
    )

    (ok true)
  )
)

(define-public (apply-late-fees (fine-id uint))
  (let
    (
      (fine-data (unwrap! (get-fine fine-id) ERR-FINE-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (var-get payment-admin)) ERR-NOT-AUTHORIZED)
    (asserts! (is-payment-overdue (get due-date fine-data)) ERR-INVALID-INPUT)
    (asserts! (not (is-eq (get status fine-data) "paid")) ERR-ALREADY-PAID)

    (let
      (
        (late-fee (calculate-late-fee (get current-amount fine-data)))
        (new-late-fees (+ (get late-fees fine-data) late-fee))
      )
      (map-set fines
        { fine-id: fine-id }
        (merge fine-data {
          late-fees: new-late-fees,
          last-updated: block-height
        })
      )
    )

    (ok true)
  )
)

(define-public (waive-fine (fine-id uint) (reason (string-ascii 200)))
  (let
    (
      (fine-data (unwrap! (get-fine fine-id) ERR-FINE-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (var-get payment-admin)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len reason) u0) ERR-INVALID-INPUT)
    (asserts! (not (is-eq (get status fine-data) "paid")) ERR-ALREADY-PAID)

    (map-set fines
      { fine-id: fine-id }
      (merge fine-data {
        current-amount: u0,
        status: "waived",
        last-updated: block-height
      })
    )

    (ok true)
  )
)

(define-public (set-payment-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get payment-admin)) ERR-NOT-AUTHORIZED)
    (var-set payment-admin new-admin)
    (ok true)
  )
)
