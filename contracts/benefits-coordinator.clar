;; Employee Benefits Management - Benefits Coordinator Contract
;; Manages benefit enrollments, claims processing, provider coordination, eligibility tracking, and life events

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-not-eligible (err u105))
(define-constant err-enrollment-closed (err u106))
(define-constant err-invalid-provider (err u107))
(define-constant err-unauthorized (err u108))
(define-constant err-invalid-event (err u109))

;; Benefit types
(define-constant benefit-type-health u1)
(define-constant benefit-type-dental u2)
(define-constant benefit-type-vision u3)
(define-constant benefit-type-life u4)
(define-constant benefit-type-retirement u5)

;; Claim status
(define-constant claim-status-pending u1)
(define-constant claim-status-approved u2)
(define-constant claim-status-rejected u3)
(define-constant claim-status-paid u4)

;; Life event types
(define-constant event-marriage u1)
(define-constant event-birth u2)
(define-constant event-adoption u3)
(define-constant event-divorce u4)
(define-constant event-death u5)

;; Data Variables
(define-data-var enrollment-counter uint u0)
(define-data-var claim-counter uint u0)
(define-data-var provider-counter uint u0)
(define-data-var life-event-counter uint u0)
(define-data-var enrollment-open bool true)

;; Data Maps

;; Employee records
(define-map employees
  principal
  {
    name: (string-ascii 100),
    employment-status: bool,
    hire-date: uint,
    eligibility-date: uint
  }
)

;; Benefit enrollments
(define-map enrollments
  uint
  {
    employee: principal,
    benefit-type: uint,
    enrollment-date: uint,
    coverage-start: uint,
    coverage-end: uint,
    premium-amount: uint,
    dependents-count: uint,
    active: bool
  }
)

;; Employee enrollment index
(define-map employee-enrollments
  { employee: principal, benefit-type: uint }
  uint
)

;; Claims records
(define-map claims
  uint
  {
    employee: principal,
    enrollment-id: uint,
    provider-id: uint,
    claim-amount: uint,
    claim-date: uint,
    service-date: uint,
    status: uint,
    approved-amount: uint,
    processed-date: uint,
    notes: (string-ascii 200)
  }
)

;; Healthcare and insurance providers
(define-map providers
  uint
  {
    name: (string-ascii 100),
    provider-type: uint,
    network-status: bool,
    registration-date: uint,
    verified: bool
  }
)

;; Life events
(define-map life-events
  uint
  {
    employee: principal,
    event-type: uint,
    event-date: uint,
    reported-date: uint,
    special-enrollment-end: uint,
    processed: bool
  }
)

;; Read-only functions

(define-read-only (get-employee (employee principal))
  (ok (map-get? employees employee))
)

(define-read-only (get-enrollment (enrollment-id uint))
  (ok (map-get? enrollments enrollment-id))
)

(define-read-only (get-employee-benefit (employee principal) (benefit-type uint))
  (ok (map-get? employee-enrollments { employee: employee, benefit-type: benefit-type }))
)

(define-read-only (get-claim (claim-id uint))
  (ok (map-get? claims claim-id))
)

(define-read-only (get-provider (provider-id uint))
  (ok (map-get? providers provider-id))
)

(define-read-only (get-life-event (event-id uint))
  (ok (map-get? life-events event-id))
)

(define-read-only (is-enrollment-open)
  (ok (var-get enrollment-open))
)

(define-read-only (get-enrollment-counter)
  (ok (var-get enrollment-counter))
)

(define-read-only (get-claim-counter)
  (ok (var-get claim-counter))
)

(define-read-only (get-provider-counter)
  (ok (var-get provider-counter))
)

;; Check employee eligibility
(define-read-only (check-eligibility (employee principal))
  (let (
    (employee-data (map-get? employees employee))
  )
    (ok (and 
      (is-some employee-data)
      (get employment-status (unwrap! employee-data (err u0)))
      (<= (get eligibility-date (unwrap! employee-data (err u0))) block-height)
    ))
  )
)

;; Public functions

;; Register employee
(define-public (register-employee (employee principal) (name (string-ascii 100)) (hire-date uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? employees employee)) err-already-exists)
    (ok (map-set employees employee {
      name: name,
      employment-status: true,
      hire-date: hire-date,
      eligibility-date: (+ hire-date u30) ;; 30 days waiting period
    }))
  )
)

;; Update employment status
(define-public (update-employment-status (employee principal) (status bool))
  (let (
    (employee-data (unwrap! (map-get? employees employee) err-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set employees employee (merge employee-data { employment-status: status })))
  )
)

;; Register healthcare provider
(define-public (register-provider (name (string-ascii 100)) (provider-type uint))
  (let (
    (provider-id (+ (var-get provider-counter) u1))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set providers provider-id {
      name: name,
      provider-type: provider-type,
      network-status: true,
      registration-date: block-height,
      verified: false
    })
    (var-set provider-counter provider-id)
    (ok provider-id)
  )
)

;; Verify provider
(define-public (verify-provider (provider-id uint))
  (let (
    (provider-data (unwrap! (map-get? providers provider-id) err-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set providers provider-id (merge provider-data { verified: true })))
  )
)

;; Toggle enrollment period
(define-public (set-enrollment-status (status bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set enrollment-open status))
  )
)

;; Enroll in benefit
(define-public (enroll-in-benefit (benefit-type uint) (coverage-start uint) (premium-amount uint) (dependents-count uint))
  (let (
    (enrollment-id (+ (var-get enrollment-counter) u1))
    (employee-data (unwrap! (map-get? employees tx-sender) err-not-found))
  )
    (asserts! (var-get enrollment-open) err-enrollment-closed)
    (asserts! (get employment-status employee-data) err-not-eligible)
    (asserts! (<= (get eligibility-date employee-data) block-height) err-not-eligible)
    (asserts! (> premium-amount u0) err-invalid-amount)
    (asserts! (is-none (map-get? employee-enrollments { employee: tx-sender, benefit-type: benefit-type })) err-already-exists)
    
    (map-set enrollments enrollment-id {
      employee: tx-sender,
      benefit-type: benefit-type,
      enrollment-date: block-height,
      coverage-start: coverage-start,
      coverage-end: (+ coverage-start u365), ;; 1 year coverage
      premium-amount: premium-amount,
      dependents-count: dependents-count,
      active: true
    })
    
    (map-set employee-enrollments 
      { employee: tx-sender, benefit-type: benefit-type }
      enrollment-id
    )
    
    (var-set enrollment-counter enrollment-id)
    (ok enrollment-id)
  )
)

;; Submit claim
(define-public (submit-claim 
  (enrollment-id uint) 
  (provider-id uint) 
  (claim-amount uint) 
  (service-date uint)
  (notes (string-ascii 200))
)
  (let (
    (claim-id (+ (var-get claim-counter) u1))
    (enrollment-data (unwrap! (map-get? enrollments enrollment-id) err-not-found))
    (provider-data (unwrap! (map-get? providers provider-id) err-not-found))
  )
    (asserts! (is-eq (get employee enrollment-data) tx-sender) err-unauthorized)
    (asserts! (get active enrollment-data) err-invalid-status)
    (asserts! (get verified provider-data) err-invalid-provider)
    (asserts! (> claim-amount u0) err-invalid-amount)
    (asserts! (>= block-height (get coverage-start enrollment-data)) err-not-eligible)
    (asserts! (<= block-height (get coverage-end enrollment-data)) err-not-eligible)
    
    (map-set claims claim-id {
      employee: tx-sender,
      enrollment-id: enrollment-id,
      provider-id: provider-id,
      claim-amount: claim-amount,
      claim-date: block-height,
      service-date: service-date,
      status: claim-status-pending,
      approved-amount: u0,
      processed-date: u0,
      notes: notes
    })
    
    (var-set claim-counter claim-id)
    (ok claim-id)
  )
)

;; Process claim (approve/reject)
(define-public (process-claim (claim-id uint) (new-status uint) (approved-amount uint))
  (let (
    (claim-data (unwrap! (map-get? claims claim-id) err-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status claim-data) claim-status-pending) err-invalid-status)
    (asserts! (or (is-eq new-status claim-status-approved) (is-eq new-status claim-status-rejected)) err-invalid-status)
    (asserts! (<= approved-amount (get claim-amount claim-data)) err-invalid-amount)
    
    (ok (map-set claims claim-id (merge claim-data {
      status: new-status,
      approved-amount: approved-amount,
      processed-date: block-height
    })))
  )
)

;; Report life event
(define-public (report-life-event (event-type uint) (event-date uint))
  (let (
    (event-id (+ (var-get life-event-counter) u1))
    (employee-data (unwrap! (map-get? employees tx-sender) err-not-found))
  )
    (asserts! (get employment-status employee-data) err-not-eligible)
    (asserts! (<= event-type event-death) err-invalid-event)
    (asserts! (>= event-type event-marriage) err-invalid-event)
    
    (map-set life-events event-id {
      employee: tx-sender,
      event-type: event-type,
      event-date: event-date,
      reported-date: block-height,
      special-enrollment-end: (+ block-height u30), ;; 30 days special enrollment
      processed: false
    })
    
    (var-set life-event-counter event-id)
    (ok event-id)
  )
)

;; Process life event
(define-public (process-life-event (event-id uint))
  (let (
    (event-data (unwrap! (map-get? life-events event-id) err-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set life-events event-id (merge event-data { processed: true })))
  )
)

;; Cancel enrollment
(define-public (cancel-enrollment (enrollment-id uint))
  (let (
    (enrollment-data (unwrap! (map-get? enrollments enrollment-id) err-not-found))
  )
    (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get employee enrollment-data))) err-unauthorized)
    (ok (map-set enrollments enrollment-id (merge enrollment-data { active: false })))
  )
)


;; title: benefits-coordinator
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

