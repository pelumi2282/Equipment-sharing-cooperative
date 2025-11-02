;; Equipment Sharing Cooperative Contract
;; Manages equipment reservations, tracking, maintenance, and deposits

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-equipment-unavailable (err u104))
(define-constant err-invalid-dates (err u105))
(define-constant err-insufficient-deposit (err u106))
(define-constant err-reservation-active (err u107))
(define-constant err-not-member (err u108))
(define-constant err-equipment-maintenance (err u109))
(define-constant err-invalid-condition (err u110))

;; Data Variables
(define-data-var equipment-counter uint u0)
(define-data-var reservation-counter uint u0)
(define-data-var member-counter uint u0)

;; Data Maps
(define-map equipment-catalog
  { equipment-id: uint }
  {
    name: (string-ascii 100),
    category: (string-ascii 50),
    deposit-amount: uint,
    daily-rate: uint,
    condition: (string-ascii 20),
    status: (string-ascii 20),
    total-rentals: uint,
    maintenance-due: uint
  }
)

(define-map reservations
  { reservation-id: uint }
  {
    equipment-id: uint,
    renter: principal,
    start-date: uint,
    end-date: uint,
    deposit-paid: uint,
    status: (string-ascii 20),
    checked-out: bool,
    checked-in: bool,
    return-condition: (string-ascii 20)
  }
)

(define-map cooperative-members
  { member: principal }
  {
    joined-at: uint,
    total-rentals: uint,
    active-reservations: uint,
    reputation-score: uint,
    deposit-balance: uint
  }
)

(define-map equipment-availability
  { equipment-id: uint, date: uint }
  { available: bool }
)

(define-map maintenance-schedule
  { equipment-id: uint }
  {
    last-maintenance: uint,
    next-maintenance: uint,
    maintenance-count: uint,
    issues-reported: uint
  }
)

(define-map member-deposits
  { member: principal, reservation-id: uint }
  { amount: uint, refunded: bool }
)

(define-map usage-statistics
  { equipment-id: uint }
  {
    total-days-rented: uint,
    total-revenue: uint,
    utilization-rate: uint
  }
)

;; Read-only functions
(define-read-only (get-equipment-info (equipment-id uint))
  (ok (map-get? equipment-catalog { equipment-id: equipment-id }))
)

(define-read-only (get-reservation-info (reservation-id uint))
  (ok (map-get? reservations { reservation-id: reservation-id }))
)

(define-read-only (get-member-info (member principal))
  (ok (map-get? cooperative-members { member: member }))
)

(define-read-only (is-equipment-available (equipment-id uint) (date uint))
  (match (map-get? equipment-availability { equipment-id: equipment-id, date: date })
    entry (ok (get available entry))
    (ok true)
  )
)

(define-read-only (get-maintenance-schedule (equipment-id uint))
  (ok (map-get? maintenance-schedule { equipment-id: equipment-id }))
)

(define-read-only (get-usage-statistics (equipment-id uint))
  (ok (map-get? usage-statistics { equipment-id: equipment-id }))
)

(define-read-only (get-equipment-counter)
  (ok (var-get equipment-counter))
)

(define-read-only (get-reservation-counter)
  (ok (var-get reservation-counter))
)

(define-read-only (is-member (member principal))
  (is-some (map-get? cooperative-members { member: member }))
)

;; Member management functions
(define-public (join-cooperative)
  (let
    (
      (current-member (map-get? cooperative-members { member: tx-sender }))
    )
    (asserts! (is-none current-member) err-already-exists)
    
    (map-set cooperative-members
      { member: tx-sender }
      {
        joined-at: block-height,
        total-rentals: u0,
        active-reservations: u0,
        reputation-score: u100,
        deposit-balance: u0
      }
    )
    
    (var-set member-counter (+ (var-get member-counter) u1))
    (ok true)
  )
)

;; Equipment management functions
(define-public (add-equipment
  (name (string-ascii 100))
  (category (string-ascii 50))
  (deposit-amount uint)
  (daily-rate uint)
)
  (let
    (
      (equipment-id (+ (var-get equipment-counter) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set equipment-catalog
      { equipment-id: equipment-id }
      {
        name: name,
        category: category,
        deposit-amount: deposit-amount,
        daily-rate: daily-rate,
        condition: "excellent",
        status: "available",
        total-rentals: u0,
        maintenance-due: (+ block-height u1000)
      }
    )
    
    (map-set maintenance-schedule
      { equipment-id: equipment-id }
      {
        last-maintenance: block-height,
        next-maintenance: (+ block-height u1000),
        maintenance-count: u0,
        issues-reported: u0
      }
    )
    
    (map-set usage-statistics
      { equipment-id: equipment-id }
      {
        total-days-rented: u0,
        total-revenue: u0,
        utilization-rate: u0
      }
    )
    
    (var-set equipment-counter equipment-id)
    (ok equipment-id)
  )
)

(define-public (update-equipment-status
  (equipment-id uint)
  (status (string-ascii 20))
)
  (let
    (
      (equipment (unwrap! (map-get? equipment-catalog { equipment-id: equipment-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set equipment-catalog
      { equipment-id: equipment-id }
      (merge equipment { status: status })
    )
    
    (ok true)
  )
)

;; Reservation functions
(define-public (reserve-equipment
  (equipment-id uint)
  (start-date uint)
  (end-date uint)
)
  (let
    (
      (equipment (unwrap! (map-get? equipment-catalog { equipment-id: equipment-id }) err-not-found))
      (member-info (unwrap! (map-get? cooperative-members { member: tx-sender }) err-not-member))
      (reservation-id (+ (var-get reservation-counter) u1))
      (rental-days (- end-date start-date))
    )
    (asserts! (>= end-date start-date) err-invalid-dates)
    (asserts! (is-eq (get status equipment) "available") err-equipment-unavailable)
    (asserts! (< block-height (get maintenance-due equipment)) err-equipment-maintenance)
    
    (map-set reservations
      { reservation-id: reservation-id }
      {
        equipment-id: equipment-id,
        renter: tx-sender,
        start-date: start-date,
        end-date: end-date,
        deposit-paid: (get deposit-amount equipment),
        status: "confirmed",
        checked-out: false,
        checked-in: false,
        return-condition: "pending"
      }
    )
    
    ;; Mark dates as unavailable
    (map-set equipment-availability
      { equipment-id: equipment-id, date: start-date }
      { available: false }
    )
    
    ;; Update member stats
    (map-set cooperative-members
      { member: tx-sender }
      (merge member-info { 
        active-reservations: (+ (get active-reservations member-info) u1)
      })
    )
    
    ;; Record deposit
    (map-set member-deposits
      { member: tx-sender, reservation-id: reservation-id }
      { amount: (get deposit-amount equipment), refunded: false }
    )
    
    (var-set reservation-counter reservation-id)
    (ok reservation-id)
  )
)

(define-public (checkout-equipment (reservation-id uint))
  (let
    (
      (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-not-found))
      (equipment (unwrap! (map-get? equipment-catalog { equipment-id: (get equipment-id reservation) }) err-not-found))
    )
    (asserts! (is-eq (get renter reservation) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status reservation) "confirmed") err-reservation-active)
    (asserts! (not (get checked-out reservation)) err-already-exists)
    
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation { checked-out: true, status: "active" })
    )
    
    (map-set equipment-catalog
      { equipment-id: (get equipment-id reservation) }
      (merge equipment { status: "rented" })
    )
    
    (ok true)
  )
)

(define-public (return-equipment
  (reservation-id uint)
  (condition (string-ascii 20))
)
  (let
    (
      (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-not-found))
      (equipment (unwrap! (map-get? equipment-catalog { equipment-id: (get equipment-id reservation) }) err-not-found))
      (member-info (unwrap! (map-get? cooperative-members { member: tx-sender }) err-not-member))
      (rental-days (- (get end-date reservation) (get start-date reservation)))
      (usage-stats (default-to 
        { total-days-rented: u0, total-revenue: u0, utilization-rate: u0 }
        (map-get? usage-statistics { equipment-id: (get equipment-id reservation) })
      ))
    )
    (asserts! (is-eq (get renter reservation) tx-sender) err-unauthorized)
    (asserts! (get checked-out reservation) err-not-found)
    (asserts! (not (get checked-in reservation)) err-already-exists)
    
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation { 
        checked-in: true, 
        status: "completed",
        return-condition: condition
      })
    )
    
    (map-set equipment-catalog
      { equipment-id: (get equipment-id reservation) }
      (merge equipment { 
        status: "available",
        condition: condition,
        total-rentals: (+ (get total-rentals equipment) u1)
      })
    )
    
    ;; Update usage statistics
    (map-set usage-statistics
      { equipment-id: (get equipment-id reservation) }
      {
        total-days-rented: (+ (get total-days-rented usage-stats) rental-days),
        total-revenue: (+ (get total-revenue usage-stats) (* rental-days (get daily-rate equipment))),
        utilization-rate: (get utilization-rate usage-stats)
      }
    )
    
    ;; Update member stats
    (map-set cooperative-members
      { member: tx-sender }
      (merge member-info { 
        active-reservations: (- (get active-reservations member-info) u1),
        total-rentals: (+ (get total-rentals member-info) u1)
      })
    )
    
    ;; Refund deposit if equipment in good condition
    (if (or (is-eq condition "excellent") (is-eq condition "good"))
      (map-set member-deposits
        { member: tx-sender, reservation-id: reservation-id }
        { amount: (get deposit-paid reservation), refunded: true }
      )
      true
    )
    
    (ok true)
  )
)

;; Maintenance functions
(define-public (schedule-maintenance (equipment-id uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-catalog { equipment-id: equipment-id }) err-not-found))
      (maintenance (unwrap! (map-get? maintenance-schedule { equipment-id: equipment-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set equipment-catalog
      { equipment-id: equipment-id }
      (merge equipment { status: "maintenance" })
    )
    
    (map-set maintenance-schedule
      { equipment-id: equipment-id }
      (merge maintenance {
        last-maintenance: block-height,
        next-maintenance: (+ block-height u1000),
        maintenance-count: (+ (get maintenance-count maintenance) u1)
      })
    )
    
    (ok true)
  )
)

(define-public (complete-maintenance (equipment-id uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-catalog { equipment-id: equipment-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status equipment) "maintenance") err-invalid-condition)
    
    (map-set equipment-catalog
      { equipment-id: equipment-id }
      (merge equipment { 
        status: "available",
        condition: "excellent",
        maintenance-due: (+ block-height u1000)
      })
    )
    
    (ok true)
  )
)

;; Initialize contract
(begin
  (var-set equipment-counter u0)
  (var-set reservation-counter u0)
  (var-set member-counter u0)
)


;; title: equipment-rental-manager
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

