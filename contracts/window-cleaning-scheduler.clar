;; Window Cleaning Scheduler Smart Contract
;; Schedule cleaning services, coordinate contractors, track completion, ensure safety protocols, and maintain building aesthetics

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-input (err u105))
(define-constant err-not-certified (err u106))
(define-constant err-job-in-progress (err u107))
(define-constant err-safety-incomplete (err u108))

;; Job Status Types
(define-constant status-scheduled u1)
(define-constant status-in-progress u2)
(define-constant status-completed u3)
(define-constant status-cancelled u4)

;; Data Variables
(define-data-var building-counter uint u0)
(define-data-var contractor-counter uint u0)
(define-data-var job-counter uint u0)
(define-data-var inspection-counter uint u0)

;; Data Maps

;; Buildings: registered commercial properties
(define-map buildings
  { building-id: uint }
  {
    property-manager: principal,
    building-name: (string-ascii 100),
    address: (string-ascii 200),
    floors: uint,
    total-windows: uint,
    last-cleaned: uint,
    active: bool
  }
)

;; Contractors: certified service providers
(define-map contractors
  { contractor-id: uint }
  {
    contractor-address: principal,
    company-name: (string-ascii 100),
    certification-number: (string-ascii 50),
    certified: bool,
    safety-trained: bool,
    total-jobs: uint,
    completed-jobs: uint,
    rating-sum: uint,
    rating-count: uint
  }
)

;; Cleaning Jobs: scheduled and tracked operations
(define-map cleaning-jobs
  { job-id: uint }
  {
    building-id: uint,
    contractor-id: uint,
    scheduled-date: uint,
    completion-date: uint,
    status: uint,
    job-description: (string-ascii 200),
    estimated-hours: uint,
    payment-amount: uint,
    safety-checklist-complete: bool,
    quality-score: uint
  }
)

;; Safety Checklists: protocol verification
(define-map safety-checklists
  { job-id: uint }
  {
    harness-inspected: bool,
    equipment-certified: bool,
    weather-cleared: bool,
    emergency-plan-reviewed: bool,
    insurance-verified: bool,
    completed-by: principal,
    completion-timestamp: uint
  }
)

;; Inspections: quality assurance records
(define-map inspections
  { inspection-id: uint }
  {
    job-id: uint,
    inspector: principal,
    inspection-date: uint,
    pre-cleaning-score: uint,
    post-cleaning-score: uint,
    notes: (string-ascii 300),
    approved: bool
  }
)

;; Building Manager Authorization
(define-map building-managers
  { manager: principal, building-id: uint }
  { authorized: bool }
)

;; Contractor Principal to ID mapping
(define-map contractor-principals
  { contractor: principal }
  { contractor-id: uint }
)

;; Public Functions

;; Register a new building
(define-public (register-building 
    (building-name (string-ascii 100))
    (address (string-ascii 200))
    (floors uint)
    (total-windows uint))
  (let
    (
      (new-building-id (+ (var-get building-counter) u1))
    )
    (asserts! (> floors u0) err-invalid-input)
    (asserts! (> total-windows u0) err-invalid-input)
    
    (map-set buildings
      { building-id: new-building-id }
      {
        property-manager: tx-sender,
        building-name: building-name,
        address: address,
        floors: floors,
        total-windows: total-windows,
        last-cleaned: u0,
        active: true
      }
    )
    
    (map-set building-managers
      { manager: tx-sender, building-id: new-building-id }
      { authorized: true }
    )
    
    (var-set building-counter new-building-id)
    (ok new-building-id)
  )
)

;; Register a new contractor
(define-public (register-contractor
    (company-name (string-ascii 100))
    (certification-number (string-ascii 50)))
  (let
    (
      (new-contractor-id (+ (var-get contractor-counter) u1))
    )
    (asserts! (is-none (map-get? contractor-principals { contractor: tx-sender })) err-already-exists)
    
    (map-set contractors
      { contractor-id: new-contractor-id }
      {
        contractor-address: tx-sender,
        company-name: company-name,
        certification-number: certification-number,
        certified: false,
        safety-trained: false,
        total-jobs: u0,
        completed-jobs: u0,
        rating-sum: u0,
        rating-count: u0
      }
    )
    
    (map-set contractor-principals
      { contractor: tx-sender }
      { contractor-id: new-contractor-id }
    )
    
    (var-set contractor-counter new-contractor-id)
    (ok new-contractor-id)
  )
)

;; Certify a contractor (owner only)
(define-public (certify-contractor (contractor-id uint) (safety-trained bool))
  (let
    (
      (contractor (unwrap! (map-get? contractors { contractor-id: contractor-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set contractors
      { contractor-id: contractor-id }
      (merge contractor { certified: true, safety-trained: safety-trained })
    )
    (ok true)
  )
)

;; Schedule a cleaning job
(define-public (schedule-cleaning-job
    (building-id uint)
    (contractor-id uint)
    (scheduled-date uint)
    (job-description (string-ascii 200))
    (estimated-hours uint)
    (payment-amount uint))
  (let
    (
      (new-job-id (+ (var-get job-counter) u1))
      (building (unwrap! (map-get? buildings { building-id: building-id }) err-not-found))
      (contractor (unwrap! (map-get? contractors { contractor-id: contractor-id }) err-not-found))
    )
    (asserts! (is-authorized-manager tx-sender building-id) err-unauthorized)
    (asserts! (get certified contractor) err-not-certified)
    (asserts! (> scheduled-date block-height) err-invalid-input)
    (asserts! (> estimated-hours u0) err-invalid-input)
    
    (map-set cleaning-jobs
      { job-id: new-job-id }
      {
        building-id: building-id,
        contractor-id: contractor-id,
        scheduled-date: scheduled-date,
        completion-date: u0,
        status: status-scheduled,
        job-description: job-description,
        estimated-hours: estimated-hours,
        payment-amount: payment-amount,
        safety-checklist-complete: false,
        quality-score: u0
      }
    )
    
    ;; Update contractor total jobs
    (map-set contractors
      { contractor-id: contractor-id }
      (merge contractor { total-jobs: (+ (get total-jobs contractor) u1) })
    )
    
    (var-set job-counter new-job-id)
    (ok new-job-id)
  )
)

;; Complete safety checklist
(define-public (complete-safety-checklist
    (job-id uint)
    (harness-inspected bool)
    (equipment-certified bool)
    (weather-cleared bool)
    (emergency-plan-reviewed bool)
    (insurance-verified bool))
  (let
    (
      (job (unwrap! (map-get? cleaning-jobs { job-id: job-id }) err-not-found))
      (contractor-data (unwrap! (map-get? contractor-principals { contractor: tx-sender }) err-not-found))
    )
    (asserts! (is-eq (get contractor-id job) (get contractor-id contractor-data)) err-unauthorized)
    (asserts! (is-eq (get status job) status-scheduled) err-invalid-status)
    
    (map-set safety-checklists
      { job-id: job-id }
      {
        harness-inspected: harness-inspected,
        equipment-certified: equipment-certified,
        weather-cleared: weather-cleared,
        emergency-plan-reviewed: emergency-plan-reviewed,
        insurance-verified: insurance-verified,
        completed-by: tx-sender,
        completion-timestamp: block-height
      }
    )
    
    ;; Update job safety status
    (map-set cleaning-jobs
      { job-id: job-id }
      (merge job { safety-checklist-complete: true })
    )
    
    (ok true)
  )
)

;; Start cleaning job
(define-public (start-cleaning-job (job-id uint))
  (let
    (
      (job (unwrap! (map-get? cleaning-jobs { job-id: job-id }) err-not-found))
      (contractor-data (unwrap! (map-get? contractor-principals { contractor: tx-sender }) err-not-found))
    )
    (asserts! (is-eq (get contractor-id job) (get contractor-id contractor-data)) err-unauthorized)
    (asserts! (is-eq (get status job) status-scheduled) err-invalid-status)
    (asserts! (get safety-checklist-complete job) err-safety-incomplete)
    
    (map-set cleaning-jobs
      { job-id: job-id }
      (merge job { status: status-in-progress })
    )
    (ok true)
  )
)

;; Complete cleaning job
(define-public (complete-cleaning-job (job-id uint))
  (let
    (
      (job (unwrap! (map-get? cleaning-jobs { job-id: job-id }) err-not-found))
      (contractor-data (unwrap! (map-get? contractor-principals { contractor: tx-sender }) err-not-found))
      (contractor (unwrap! (map-get? contractors { contractor-id: (get contractor-id job) }) err-not-found))
      (building (unwrap! (map-get? buildings { building-id: (get building-id job) }) err-not-found))
    )
    (asserts! (is-eq (get contractor-id job) (get contractor-id contractor-data)) err-unauthorized)
    (asserts! (is-eq (get status job) status-in-progress) err-invalid-status)
    
    (map-set cleaning-jobs
      { job-id: job-id }
      (merge job { 
        status: status-completed,
        completion-date: block-height
      })
    )
    
    ;; Update contractor completed jobs
    (map-set contractors
      { contractor-id: (get contractor-id job) }
      (merge contractor { completed-jobs: (+ (get completed-jobs contractor) u1) })
    )
    
    ;; Update building last cleaned
    (map-set buildings
      { building-id: (get building-id job) }
      (merge building { last-cleaned: block-height })
    )
    
    (ok true)
  )
)

;; Create inspection record
(define-public (create-inspection
    (job-id uint)
    (pre-cleaning-score uint)
    (post-cleaning-score uint)
    (notes (string-ascii 300))
    (approved bool))
  (let
    (
      (new-inspection-id (+ (var-get inspection-counter) u1))
      (job (unwrap! (map-get? cleaning-jobs { job-id: job-id }) err-not-found))
    )
    (asserts! (is-authorized-manager tx-sender (get building-id job)) err-unauthorized)
    (asserts! (<= pre-cleaning-score u100) err-invalid-input)
    (asserts! (<= post-cleaning-score u100) err-invalid-input)
    
    (map-set inspections
      { inspection-id: new-inspection-id }
      {
        job-id: job-id,
        inspector: tx-sender,
        inspection-date: block-height,
        pre-cleaning-score: pre-cleaning-score,
        post-cleaning-score: post-cleaning-score,
        notes: notes,
        approved: approved
      }
    )
    
    ;; Update job quality score
    (map-set cleaning-jobs
      { job-id: job-id }
      (merge job { quality-score: post-cleaning-score })
    )
    
    (var-set inspection-counter new-inspection-id)
    (ok new-inspection-id)
  )
)

;; Rate contractor performance
(define-public (rate-contractor (contractor-id uint) (rating uint))
  (let
    (
      (contractor (unwrap! (map-get? contractors { contractor-id: contractor-id }) err-not-found))
    )
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-input)
    
    (map-set contractors
      { contractor-id: contractor-id }
      (merge contractor {
        rating-sum: (+ (get rating-sum contractor) rating),
        rating-count: (+ (get rating-count contractor) u1)
      })
    )
    (ok true)
  )
)

;; Cancel cleaning job
(define-public (cancel-cleaning-job (job-id uint))
  (let
    (
      (job (unwrap! (map-get? cleaning-jobs { job-id: job-id }) err-not-found))
    )
    (asserts! (is-authorized-manager tx-sender (get building-id job)) err-unauthorized)
    (asserts! (not (is-eq (get status job) status-completed)) err-invalid-status)
    
    (map-set cleaning-jobs
      { job-id: job-id }
      (merge job { status: status-cancelled })
    )
    (ok true)
  )
)

;; Authorize additional building manager
(define-public (authorize-manager (manager principal) (building-id uint))
  (let
    (
      (building (unwrap! (map-get? buildings { building-id: building-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get property-manager building)) err-unauthorized)
    
    (map-set building-managers
      { manager: manager, building-id: building-id }
      { authorized: true }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get building details
(define-read-only (get-building (building-id uint))
  (map-get? buildings { building-id: building-id })
)

;; Get contractor details
(define-read-only (get-contractor (contractor-id uint))
  (map-get? contractors { contractor-id: contractor-id })
)

;; Get contractor by principal
(define-read-only (get-contractor-id (contractor principal))
  (map-get? contractor-principals { contractor: contractor })
)

;; Get cleaning job details
(define-read-only (get-cleaning-job (job-id uint))
  (map-get? cleaning-jobs { job-id: job-id })
)

;; Get safety checklist
(define-read-only (get-safety-checklist (job-id uint))
  (map-get? safety-checklists { job-id: job-id })
)

;; Get inspection details
(define-read-only (get-inspection (inspection-id uint))
  (map-get? inspections { inspection-id: inspection-id })
)

;; Get contractor average rating
(define-read-only (get-contractor-rating (contractor-id uint))
  (match (map-get? contractors { contractor-id: contractor-id })
    contractor
      (if (> (get rating-count contractor) u0)
        (ok (/ (get rating-sum contractor) (get rating-count contractor)))
        (ok u0)
      )
    err-not-found
  )
)

;; Check if manager is authorized
(define-read-only (is-authorized-manager (manager principal) (building-id uint))
  (default-to false
    (get authorized (map-get? building-managers { manager: manager, building-id: building-id }))
  )
)

;; Get total counts
(define-read-only (get-building-count)
  (ok (var-get building-counter))
)

(define-read-only (get-contractor-count)
  (ok (var-get contractor-counter))
)

(define-read-only (get-job-count)
  (ok (var-get job-counter))
)

(define-read-only (get-inspection-count)
  (ok (var-get inspection-counter))
)


;; title: window-cleaning-scheduler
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

