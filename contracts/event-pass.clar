;; ------------------------------------------------
;; Contract: event-pass
;; Trustless On-Chain Event Ticketing & Access System
;; ------------------------------------------------

(define-constant ERR_NOT_ADMIN (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_SOLD_OUT (err u102))
(define-constant ERR_ALREADY_HAS_TICKET (err u103))
(define-constant ERR_EVENT_CANCELED (err u104))

;; Contract owner (super admin)
(define-data-var contract-owner principal tx-sender)

;; Event data structure
(define-map events
  { id: uint }
  { organizer: principal,
    title: (string-ascii 50),
    date: (string-ascii 20),
    ticket-price: uint,
    total-tickets: uint,
    tickets-sold: uint,
    canceled: bool })

(define-data-var event-counter uint u0)

;; Tickets (NFT-like but simple mapping)
(define-map tickets
  { event-id: uint, holder: principal }
  { valid: bool })

;; ------------------------------
;; Event Functions
;; ------------------------------

;; Create a new event
(define-public (create-event (title (string-ascii 50)) (date (string-ascii 20)) (ticket-price uint) (total-tickets uint))
  (begin
    (var-set event-counter (+ (var-get event-counter) u1))
    (map-set events { id: (var-get event-counter) }
      { organizer: tx-sender,
        title: title,
        date: date,
        ticket-price: ticket-price,
        total-tickets: total-tickets,
        tickets-sold: u0,
        canceled: false })
    (ok (var-get event-counter))))

;; Cancel an event (only organizer)
(define-public (cancel-event (event-id uint))
  (let ((ev (map-get? events { id: event-id })))
    (if (is-some ev)
        (let ((e (unwrap-panic ev)))
          (if (is-eq tx-sender (get organizer e))
              (begin
                (map-set events { id: event-id }
                  { organizer: (get organizer e),
                    title: (get title e),
                    date: (get date e),
                    ticket-price: (get ticket-price e),
                    total-tickets: (get total-tickets e),
                    tickets-sold: (get tickets-sold e),
                    canceled: true })
                (ok true))
              ERR_NOT_ADMIN))
        ERR_NOT_FOUND)))

;; ------------------------------
;; Ticket Functions
;; ------------------------------

;; Buy a ticket
(define-public (buy-ticket (event-id uint))
  (let ((ev (map-get? events { id: event-id })))
    (if (not (is-some ev))
        ERR_NOT_FOUND
        (let ((e (unwrap-panic ev)))
          (if (get canceled e)
              ERR_EVENT_CANCELED
              (if (>= (get tickets-sold e) (get total-tickets e))
                  ERR_SOLD_OUT
                  (if (is-some (map-get? tickets { event-id: event-id, holder: tx-sender }))
                      ERR_ALREADY_HAS_TICKET
                      (let ((transfer-result (stx-transfer? (get ticket-price e) tx-sender (get organizer e))))
                        (if (is-ok transfer-result)
                            (begin
                              (map-set tickets { event-id: event-id, holder: tx-sender } { valid: true })
                              (map-set events { id: event-id }
                                { organizer: (get organizer e),
                                  title: (get title e),
                                  date: (get date e),
                                  ticket-price: (get ticket-price e),
                                  total-tickets: (get total-tickets e),
                                  tickets-sold: (+ (get tickets-sold e) u1),
                                  canceled: false })
                              (ok true))
                            transfer-result)))))))))

;; Verify ticket
(define-read-only (verify-ticket (event-id uint) (user principal))
  (let ((ticket (map-get? tickets { event-id: event-id, holder: user })))
    (if (is-some ticket)
      (ok (get valid (unwrap-panic ticket)))
      ERR_NOT_FOUND)))

;; ------------------------------
;; Read-Only Helpers
;; ------------------------------

(define-read-only (get-event (event-id uint))
  (map-get? events { id: event-id }))

(define-read-only (has-ticket (event-id uint) (user principal))
  (map-get? tickets { event-id: event-id, holder: user }))
