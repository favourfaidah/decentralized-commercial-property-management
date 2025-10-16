;; Maintenance Coordination System Contract
;; Coordinate property maintenance and repair services, manage work orders,
;; track service completion, handle tenant requests, and optimize maintenance schedules

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u400))
(define-constant ERR-WORK-ORDER-NOT-FOUND (err u401))
(define-constant ERR-PROPERTY-NOT-FOUND (err u402))
(define-constant ERR-SERVICE-PROVIDER-NOT-FOUND (err u403))
(define-constant ERR-INVALID-PARAMETERS (err u404))
(define-constant ERR-WORK-ORDER-ALREADY-ASSIGNED (err u405))
(define-constant ERR-WORK-ORDER-COMPLETED (err u406))
(define-constant ERR-INSUFFICIENT-FUNDS (err u407))
(define-constant ERR-INVALID-STATUS (err u408))
(define-constant ERR-MAINTENANCE-OVERDUE (err u409))

;; Work order status constants
(define-constant WORK-ORDER-STATUS-PENDING u1)
(define-constant WORK-ORDER-STATUS-ASSIGNED u2)
(define-constant WORK-ORDER-STATUS-IN-PROGRESS u3)
(define-constant WORK-ORDER-STATUS-COMPLETED u4)
(define-constant WORK-ORDER-STATUS-CANCELLED u5)
(define-constant WORK-ORDER-STATUS-ON-HOLD u6)

;; Priority levels
(define-constant PRIORITY-LOW u1)
(define-constant PRIORITY-MEDIUM u2)
(define-constant PRIORITY-HIGH u3)
(define-constant PRIORITY-EMERGENCY u4)

;; Maintenance types
(define-constant MAINTENANCE-TYPE-PREVENTIVE u1)
(define-constant MAINTENANCE-TYPE-CORRECTIVE u2)
(define-constant MAINTENANCE-TYPE-EMERGENCY u3)
(define-constant MAINTENANCE-TYPE-ROUTINE u4)

;; Data Maps

;; Property maintenance information
(define-map property-maintenance-info
  { property-id: uint }
  {
    property-manager: principal,
    last-inspection-date: uint,
    next-scheduled-maintenance: uint,
    maintenance-budget: uint,
    spent-budget: uint,
    total-work-orders: uint,
    completed-work-orders: uint,
    average-completion-time: uint
  }
)

;; Service provider registry
(define-map service-providers
  { provider-id: uint }
  {
    provider-address: principal,
    company-name: (string-ascii 150),
    specialties: (list 10 (string-ascii 100)),
    contact-phone: (string-ascii 20),
    contact-email: (string-ascii 100),
    hourly-rate: uint,
    rating: uint,
    total-jobs: uint,
    completed-jobs: uint,
    is-verified: bool,
    is-active: bool,
    registration-date: uint
  }
)

;; Work order tracking
(define-map work-orders
  { work-order-id: uint }
  {
    property-id: uint,
    requester: principal,
    assigned-provider: uint,
    title: (string-ascii 200),
    description: (string-ascii 500),
    category: (string-ascii 100),
    priority: uint,
    maintenance-type: uint,
    estimated-cost: uint,
    actual-cost: uint,
    status: uint,
    created-date: uint,
    assigned-date: uint,
    started-date: uint,
    completed-date: uint,
    due-date: uint,
    location: (string-ascii 200),
    required-materials: (list 10 (string-ascii 100)),
    completion-notes: (string-ascii 300)
  }
)

;; Maintenance schedules
(define-map maintenance-schedules
  { schedule-id: uint }
  {
    property-id: uint,
    maintenance-type: uint,
    description: (string-ascii 300),
    frequency-days: uint,
    last-performed: uint,
    next-due: uint,
    assigned-provider: uint,
    estimated-cost: uint,
    is-active: bool,
    created-by: principal,
    priority: uint
  }
)

;; Service completion tracking
(define-map service-completions
  { work-order-id: uint }
  {
    completion-photos: (list 5 (string-ascii 200)),
    materials-used: (list 10 (string-ascii 100)),
    labor-hours: uint,
    quality-rating: uint,
    tenant-satisfaction: uint,
    warranty-period: uint,
    follow-up-required: bool,
    completion-verified: bool,
    verified-by: principal,
    verification-date: uint
  }
)

;; Tenant maintenance requests
(define-map tenant-requests
  { request-id: uint }
  {
    tenant-address: principal,
    property-id: uint,
    request-type: (string-ascii 100),
    description: (string-ascii 400),
    urgency: uint,
    submitted-date: uint,
    work-order-id: uint,
    status: uint,
    response-time: uint,
    resolution-time: uint,
    tenant-feedback: (string-ascii 300)
  }
)

;; Maintenance costs tracking
(define-map maintenance-costs
  { cost-id: uint }
  {
    work-order-id: uint,
    cost-type: (string-ascii 100),
    amount: uint,
    description: (string-ascii 200),
    vendor: (string-ascii 150),
    date-incurred: uint,
    approved-by: principal,
    is-approved: bool
  }
)

;; Data Variables
(define-data-var work-order-counter uint u0)
(define-data-var provider-counter uint u0)
(define-data-var schedule-counter uint u0)
(define-data-var request-counter uint u0)
(define-data-var cost-counter uint u0)
(define-data-var emergency-response-time uint u2) ;; 2 hours
(define-data-var standard-response-time uint u24) ;; 24 hours

;; Private Functions

;; Validate work order parameters
(define-private (validate-work-order-params (property-id uint) (priority uint) (maintenance-type uint))
  (and
    (> property-id u0)
    (>= priority PRIORITY-LOW)
    (<= priority PRIORITY-EMERGENCY)
    (>= maintenance-type MAINTENANCE-TYPE-PREVENTIVE)
    (<= maintenance-type MAINTENANCE-TYPE-ROUTINE)
  )
)

;; Calculate response time based on priority
(define-private (calculate-response-time (priority uint))
  (if (is-eq priority PRIORITY-EMERGENCY)
    (var-get emergency-response-time)
    (var-get standard-response-time)
  )
)

;; Check authorization for work order operations
(define-private (is-work-order-authorized (work-order-id uint) (user principal))
  (match (map-get? work-orders {work-order-id: work-order-id})
    work-order (or
      (is-eq user (get requester work-order))
      (match (map-get? property-maintenance-info {property-id: (get property-id work-order)})
        prop-info (is-eq user (get property-manager prop-info))
        false
      )
      (is-eq user CONTRACT-OWNER)
    )
    false
  )
)

;; Calculate completion time in hours
(define-private (calculate-completion-time (start-date uint) (end-date uint))
  (/ (- end-date start-date) u1) ;; Simplified calculation
)

;; Update provider statistics
(define-private (update-provider-stats (provider-id uint) (completed bool))
  (let (
    (provider (map-get? service-providers {provider-id: provider-id}))
  )
    (if (is-some provider)
      (let (
        (current-provider (unwrap-panic provider))
      )
        (map-set service-providers
          {provider-id: provider-id}
          (merge current-provider {
            completed-jobs: (if completed (+ (get completed-jobs current-provider) u1) (get completed-jobs current-provider)),
            total-jobs: (+ (get total-jobs current-provider) u1)
          })
        )
      )
      false
    )
  )
)

;; Public Functions

;; Register a new service provider
(define-public (register-service-provider
  (company-name (string-ascii 150))
  (specialties (list 10 (string-ascii 100)))
  (contact-phone (string-ascii 20))
  (contact-email (string-ascii 100))
  (hourly-rate uint)
)
  (let (
    (provider-id (+ (var-get provider-counter) u1))
  )
    (asserts! (> (len company-name) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> (len specialties) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> hourly-rate u0) ERR-INVALID-PARAMETERS)
    
    ;; Create service provider record
    (map-set service-providers
      {provider-id: provider-id}
      {
        provider-address: tx-sender,
        company-name: company-name,
        specialties: specialties,
        contact-phone: contact-phone,
        contact-email: contact-email,
        hourly-rate: hourly-rate,
        rating: u0,
        total-jobs: u0,
        completed-jobs: u0,
        is-verified: false,
        is-active: true,
        registration-date: stacks-block-height
      }
    )
    
    ;; Update counter
    (var-set provider-counter provider-id)
    
    (print {event: "provider-registered", provider-id: provider-id, company: company-name})
    (ok provider-id)
  )
)

;; Initialize property maintenance tracking
(define-public (initialize-property-maintenance
  (property-id uint)
  (maintenance-budget uint)
)
  (begin
    (asserts! (> property-id u0) ERR-INVALID-PARAMETERS)
    (asserts! (> maintenance-budget u0) ERR-INVALID-PARAMETERS)
    
    ;; Initialize property maintenance info
    (map-set property-maintenance-info
      {property-id: property-id}
      {
        property-manager: tx-sender,
        last-inspection-date: stacks-block-height,
        next-scheduled-maintenance: (+ stacks-block-height u30), ;; 30 blocks later
        maintenance-budget: maintenance-budget,
        spent-budget: u0,
        total-work-orders: u0,
        completed-work-orders: u0,
        average-completion-time: u0
      }
    )
    
    (print {event: "property-maintenance-initialized", property-id: property-id})
    (ok true)
  )
)

;; Create a new work order
(define-public (create-work-order
  (property-id uint)
  (title (string-ascii 200))
  (description (string-ascii 500))
  (category (string-ascii 100))
  (priority uint)
  (maintenance-type uint)
  (estimated-cost uint)
  (due-date uint)
  (location (string-ascii 200))
  (required-materials (list 10 (string-ascii 100)))
)
  (let (
    (work-order-id (+ (var-get work-order-counter) u1))
    (prop-info (map-get? property-maintenance-info {property-id: property-id}))
  )
    (asserts! (validate-work-order-params property-id priority maintenance-type) ERR-INVALID-PARAMETERS)
    (asserts! (> (len title) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> due-date stacks-block-height) ERR-INVALID-PARAMETERS)
    
    ;; Create work order
    (map-set work-orders
      {work-order-id: work-order-id}
      {
        property-id: property-id,
        requester: tx-sender,
        assigned-provider: u0,
        title: title,
        description: description,
        category: category,
        priority: priority,
        maintenance-type: maintenance-type,
        estimated-cost: estimated-cost,
        actual-cost: u0,
        status: WORK-ORDER-STATUS-PENDING,
        created-date: stacks-block-height,
        assigned-date: u0,
        started-date: u0,
        completed-date: u0,
        due-date: due-date,
        location: location,
        required-materials: required-materials,
        completion-notes: ""
      }
    )
    
    ;; Update property maintenance info
    (match prop-info
      info (map-set property-maintenance-info
        {property-id: property-id}
        (merge info {total-work-orders: (+ (get total-work-orders info) u1)})
      )
      true ;; Property info doesn't exist, work order still created
    )
    
    ;; Update counter
    (var-set work-order-counter work-order-id)
    
    (print {event: "work-order-created", work-order-id: work-order-id, property-id: property-id, priority: priority})
    (ok work-order-id)
  )
)

;; Assign work order to service provider
(define-public (assign-work-order (work-order-id uint) (provider-id uint))
  (let (
    (work-order (unwrap! (map-get? work-orders {work-order-id: work-order-id}) ERR-WORK-ORDER-NOT-FOUND))
    (provider (unwrap! (map-get? service-providers {provider-id: provider-id}) ERR-SERVICE-PROVIDER-NOT-FOUND))
  )
    (asserts! (is-work-order-authorized work-order-id tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status work-order) WORK-ORDER-STATUS-PENDING) ERR-WORK-ORDER-ALREADY-ASSIGNED)
    (asserts! (get is-active provider) ERR-SERVICE-PROVIDER-NOT-FOUND)
    
    ;; Update work order with assignment
    (map-set work-orders
      {work-order-id: work-order-id}
      (merge work-order {
        assigned-provider: provider-id,
        status: WORK-ORDER-STATUS-ASSIGNED,
        assigned-date: stacks-block-height
      })
    )
    
    ;; Update provider stats
    (update-provider-stats provider-id false)
    
    (print {event: "work-order-assigned", work-order-id: work-order-id, provider-id: provider-id})
    (ok true)
  )
)

;; Start work on assigned order
(define-public (start-work (work-order-id uint))
  (let (
    (work-order (unwrap! (map-get? work-orders {work-order-id: work-order-id}) ERR-WORK-ORDER-NOT-FOUND))
    (provider (unwrap! (map-get? service-providers {provider-id: (get assigned-provider work-order)}) ERR-SERVICE-PROVIDER-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get provider-address provider)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status work-order) WORK-ORDER-STATUS-ASSIGNED) ERR-INVALID-STATUS)
    
    ;; Update work order status
    (map-set work-orders
      {work-order-id: work-order-id}
      (merge work-order {
        status: WORK-ORDER-STATUS-IN-PROGRESS,
        started-date: stacks-block-height
      })
    )
    
    (print {event: "work-started", work-order-id: work-order-id})
    (ok true)
  )
)

;; Complete work order
(define-public (complete-work-order
  (work-order-id uint)
  (actual-cost uint)
  (completion-notes (string-ascii 300))
  (materials-used (list 10 (string-ascii 100)))
  (labor-hours uint)
)
  (let (
    (work-order (unwrap! (map-get? work-orders {work-order-id: work-order-id}) ERR-WORK-ORDER-NOT-FOUND))
    (provider (unwrap! (map-get? service-providers {provider-id: (get assigned-provider work-order)}) ERR-SERVICE-PROVIDER-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get provider-address provider)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status work-order) WORK-ORDER-STATUS-IN-PROGRESS) ERR-INVALID-STATUS)
    (asserts! (> actual-cost u0) ERR-INVALID-PARAMETERS)
    
    ;; Update work order completion
    (map-set work-orders
      {work-order-id: work-order-id}
      (merge work-order {
        actual-cost: actual-cost,
        status: WORK-ORDER-STATUS-COMPLETED,
        completed-date: stacks-block-height,
        completion-notes: completion-notes
      })
    )
    
    ;; Create completion record
    (map-set service-completions
      {work-order-id: work-order-id}
      {
        completion-photos: (list),
        materials-used: materials-used,
        labor-hours: labor-hours,
        quality-rating: u0,
        tenant-satisfaction: u0,
        warranty-period: u30, ;; Default 30 days
        follow-up-required: false,
        completion-verified: false,
        verified-by: tx-sender,
        verification-date: u0
      }
    )
    
    ;; Update provider stats
    (update-provider-stats (get assigned-provider work-order) true)
    
    (print {event: "work-completed", work-order-id: work-order-id, actual-cost: actual-cost})
    (ok true)
  )
)

;; Submit tenant maintenance request
(define-public (submit-tenant-request
  (property-id uint)
  (request-type (string-ascii 100))
  (description (string-ascii 400))
  (urgency uint)
)
  (let (
    (request-id (+ (var-get request-counter) u1))
  )
    (asserts! (> property-id u0) ERR-INVALID-PARAMETERS)
    (asserts! (> (len description) u0) ERR-INVALID-PARAMETERS)
    (asserts! (<= urgency PRIORITY-EMERGENCY) ERR-INVALID-PARAMETERS)
    
    ;; Create tenant request
    (map-set tenant-requests
      {request-id: request-id}
      {
        tenant-address: tx-sender,
        property-id: property-id,
        request-type: request-type,
        description: description,
        urgency: urgency,
        submitted-date: stacks-block-height,
        work-order-id: u0,
        status: WORK-ORDER-STATUS-PENDING,
        response-time: u0,
        resolution-time: u0,
        tenant-feedback: ""
      }
    )
    
    ;; Update counter
    (var-set request-counter request-id)
    
    (print {event: "tenant-request-submitted", request-id: request-id, property-id: property-id, urgency: urgency})
    (ok request-id)
  )
)

;; Schedule recurring maintenance
(define-public (schedule-maintenance
  (property-id uint)
  (maintenance-type uint)
  (description (string-ascii 300))
  (frequency-days uint)
  (assigned-provider uint)
  (estimated-cost uint)
  (priority uint)
)
  (let (
    (schedule-id (+ (var-get schedule-counter) u1))
  )
    (asserts! (> property-id u0) ERR-INVALID-PARAMETERS)
    (asserts! (> frequency-days u0) ERR-INVALID-PARAMETERS)
    (asserts! (> estimated-cost u0) ERR-INVALID-PARAMETERS)
    
    ;; Create maintenance schedule
    (map-set maintenance-schedules
      {schedule-id: schedule-id}
      {
        property-id: property-id,
        maintenance-type: maintenance-type,
        description: description,
        frequency-days: frequency-days,
        last-performed: stacks-block-height,
        next-due: (+ stacks-block-height frequency-days),
        assigned-provider: assigned-provider,
        estimated-cost: estimated-cost,
        is-active: true,
        created-by: tx-sender,
        priority: priority
      }
    )
    
    ;; Update counter
    (var-set schedule-counter schedule-id)
    
    (print {event: "maintenance-scheduled", schedule-id: schedule-id, property-id: property-id})
    (ok schedule-id)
  )
)

;; Read-only functions

;; Get work order details
(define-read-only (get-work-order (work-order-id uint))
  (map-get? work-orders {work-order-id: work-order-id})
)

;; Get service provider details
(define-read-only (get-service-provider (provider-id uint))
  (map-get? service-providers {provider-id: provider-id})
)

;; Get property maintenance info
(define-read-only (get-property-maintenance-info (property-id uint))
  (map-get? property-maintenance-info {property-id: property-id})
)

;; Get tenant request details
(define-read-only (get-tenant-request (request-id uint))
  (map-get? tenant-requests {request-id: request-id})
)

;; Get maintenance schedule
(define-read-only (get-maintenance-schedule (schedule-id uint))
  (map-get? maintenance-schedules {schedule-id: schedule-id})
)

;; Get service completion details
(define-read-only (get-service-completion (work-order-id uint))
  (map-get? service-completions {work-order-id: work-order-id})
)

;; Get total work orders count
(define-read-only (get-total-work-orders)
  (var-get work-order-counter)
)

;; Get total service providers count
(define-read-only (get-total-service-providers)
  (var-get provider-counter)
)

;; Check if maintenance is overdue
(define-read-only (is-maintenance-overdue (schedule-id uint))
  (match (map-get? maintenance-schedules {schedule-id: schedule-id})
    schedule (> stacks-block-height (get next-due schedule))
    false
  )
)

