;; Lease Agreement Manager Contract
;; Manage commercial lease agreements and tenant relationships, track lease terms,
;; handle renewals and modifications, ensure compliance, and automate rent collection

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u300))
(define-constant ERR-LEASE-NOT-FOUND (err u301))
(define-constant ERR-PROPERTY-NOT-FOUND (err u302))
(define-constant ERR-TENANT-NOT-FOUND (err u303))
(define-constant ERR-INVALID-PARAMETERS (err u304))
(define-constant ERR-LEASE-ALREADY-EXISTS (err u305))
(define-constant ERR-LEASE-EXPIRED (err u306))
(define-constant ERR-LEASE-TERMINATED (err u307))
(define-constant ERR-PAYMENT-ALREADY-PROCESSED (err u308))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u309))
(define-constant ERR-LEASE-NOT-ACTIVE (err u310))

;; Lease status constants
(define-constant LEASE-STATUS-PENDING u1)
(define-constant LEASE-STATUS-ACTIVE u2)
(define-constant LEASE-STATUS-EXPIRED u3)
(define-constant LEASE-STATUS-TERMINATED u4)
(define-constant LEASE-STATUS-RENEWED u5)

;; Payment status constants
(define-constant PAYMENT-STATUS-PENDING u1)
(define-constant PAYMENT-STATUS-PAID u2)
(define-constant PAYMENT-STATUS-OVERDUE u3)
(define-constant PAYMENT-STATUS-PARTIAL u4)

;; Property type constants
(define-constant PROPERTY-TYPE-OFFICE u1)
(define-constant PROPERTY-TYPE-RETAIL u2)
(define-constant PROPERTY-TYPE-WAREHOUSE u3)
(define-constant PROPERTY-TYPE-INDUSTRIAL u4)

;; Data Maps

;; Property information mapping
(define-map properties
  { property-id: uint }
  {
    owner: principal,
    property-type: uint,
    address: (string-ascii 200),
    total-area: uint,
    available-area: uint,
    base-rent-per-sqft: uint,
    amenities: (list 10 (string-ascii 100)),
    is-available: bool,
    created-at: uint,
    last-updated: uint
  }
)

;; Tenant information mapping
(define-map tenants
  { tenant-id: uint }
  {
    tenant-address: principal,
    business-name: (string-ascii 150),
    contact-person: (string-ascii 100),
    phone: (string-ascii 20),
    email: (string-ascii 100),
    business-type: (string-ascii 100),
    credit-score: uint,
    registration-date: uint,
    is-active: bool
  }
)

;; Lease agreement mapping
(define-map lease-agreements
  { lease-id: uint }
  {
    property-id: uint,
    tenant-id: uint,
    landlord: principal,
    lease-area: uint,
    monthly-rent: uint,
    security-deposit: uint,
    lease-start-date: uint,
    lease-end-date: uint,
    rent-due-day: uint,
    status: uint,
    terms-and-conditions: (string-ascii 500),
    created-at: uint,
    last-modified: uint,
    renewal-count: uint
  }
)

;; Rent payment tracking
(define-map rent-payments
  { lease-id: uint, payment-period: uint }
  {
    amount-due: uint,
    amount-paid: uint,
    due-date: uint,
    payment-date: uint,
    status: uint,
    late-fees: uint,
    payment-method: (string-ascii 50),
    notes: (string-ascii 200)
  }
)

;; Lease modifications tracking
(define-map lease-modifications
  { lease-id: uint, modification-id: uint }
  {
    modification-type: (string-ascii 100),
    old-value: (string-ascii 200),
    new-value: (string-ascii 200),
    effective-date: uint,
    approved-by: principal,
    modification-date: uint,
    is-approved: bool
  }
)

;; Compliance tracking
(define-map compliance-records
  { lease-id: uint, compliance-id: uint }
  {
    compliance-type: (string-ascii 100),
    requirement: (string-ascii 300),
    status: uint,
    due-date: uint,
    completion-date: uint,
    responsible-party: principal,
    notes: (string-ascii 200)
  }
)

;; Data Variables
(define-data-var property-counter uint u0)
(define-data-var tenant-counter uint u0)
(define-data-var lease-counter uint u0)
(define-data-var modification-counter uint u0)
(define-data-var compliance-counter uint u0)
(define-data-var default-late-fee-percentage uint u5) ;; 5% late fee

;; Private Functions

;; Validate lease parameters
(define-private (validate-lease-params (property-id uint) (tenant-id uint) (monthly-rent uint) (start-date uint) (end-date uint))
  (and
    (> property-id u0)
    (> tenant-id u0)
    (> monthly-rent u0)
    (> end-date start-date)
    (>= start-date stacks-block-height)
  )
)

;; Check if lease is active
(define-private (is-lease-active (lease-id uint))
  (match (map-get? lease-agreements {lease-id: lease-id})
    lease (and
      (is-eq (get status lease) LEASE-STATUS-ACTIVE)
      (>= stacks-block-height (get lease-start-date lease))
      (<= stacks-block-height (get lease-end-date lease))
    )
    false
  )
)

;; Calculate late fees
(define-private (calculate-late-fees (amount-due uint) (days-overdue uint))
  (if (> days-overdue u0)
    (/ (* amount-due (var-get default-late-fee-percentage) days-overdue) (* u100 u30)) ;; Per day calculation
    u0
  )
)

;; Check authorization for lease operations
(define-private (is-lease-authorized (lease-id uint) (user principal))
  (match (map-get? lease-agreements {lease-id: lease-id})
    lease (or
      (is-eq user (get landlord lease))
      (match (map-get? tenants {tenant-id: (get tenant-id lease)})
        tenant (is-eq user (get tenant-address tenant))
        false
      )
      (is-eq user CONTRACT-OWNER)
    )
    false
  )
)

;; Generate payment period identifier
(define-private (generate-payment-period (lease-start uint) (current-date uint))
  (/ (- current-date lease-start) u30) ;; Assuming 30-day months
)

;; Public Functions

;; Register a new property
(define-public (register-property
  (property-type uint)
  (address (string-ascii 200))
  (total-area uint)
  (base-rent-per-sqft uint)
  (amenities (list 10 (string-ascii 100)))
)
  (let (
    (property-id (+ (var-get property-counter) u1))
  )
    (asserts! (> total-area u0) ERR-INVALID-PARAMETERS)
    (asserts! (> base-rent-per-sqft u0) ERR-INVALID-PARAMETERS)
    (asserts! (<= property-type u4) ERR-INVALID-PARAMETERS)
    
    ;; Create property record
    (map-set properties
      {property-id: property-id}
      {
        owner: tx-sender,
        property-type: property-type,
        address: address,
        total-area: total-area,
        available-area: total-area,
        base-rent-per-sqft: base-rent-per-sqft,
        amenities: amenities,
        is-available: true,
        created-at: stacks-block-height,
        last-updated: stacks-block-height
      }
    )
    
    ;; Update counter
    (var-set property-counter property-id)
    
    (print {event: "property-registered", property-id: property-id, owner: tx-sender})
    (ok property-id)
  )
)

;; Register a new tenant
(define-public (register-tenant
  (business-name (string-ascii 150))
  (contact-person (string-ascii 100))
  (phone (string-ascii 20))
  (email (string-ascii 100))
  (business-type (string-ascii 100))
  (credit-score uint)
)
  (let (
    (tenant-id (+ (var-get tenant-counter) u1))
  )
    (asserts! (> (len business-name) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> (len contact-person) u0) ERR-INVALID-PARAMETERS)
    (asserts! (<= credit-score u850) ERR-INVALID-PARAMETERS) ;; Max credit score 850
    
    ;; Create tenant record
    (map-set tenants
      {tenant-id: tenant-id}
      {
        tenant-address: tx-sender,
        business-name: business-name,
        contact-person: contact-person,
        phone: phone,
        email: email,
        business-type: business-type,
        credit-score: credit-score,
        registration-date: stacks-block-height,
        is-active: true
      }
    )
    
    ;; Update counter
    (var-set tenant-counter tenant-id)
    
    (print {event: "tenant-registered", tenant-id: tenant-id, tenant-address: tx-sender})
    (ok tenant-id)
  )
)

;; Create a new lease agreement
(define-public (create-lease
  (property-id uint)
  (tenant-id uint)
  (lease-area uint)
  (monthly-rent uint)
  (security-deposit uint)
  (lease-start-date uint)
  (lease-end-date uint)
  (rent-due-day uint)
  (terms-and-conditions (string-ascii 500))
)
  (let (
    (lease-id (+ (var-get lease-counter) u1))
    (property (unwrap! (map-get? properties {property-id: property-id}) ERR-PROPERTY-NOT-FOUND))
    (tenant (unwrap! (map-get? tenants {tenant-id: tenant-id}) ERR-TENANT-NOT-FOUND))
  )
    (asserts! (validate-lease-params property-id tenant-id monthly-rent lease-start-date lease-end-date) ERR-INVALID-PARAMETERS)
    (asserts! (is-eq tx-sender (get owner property)) ERR-UNAUTHORIZED)
    (asserts! (get is-available property) ERR-PROPERTY-NOT-FOUND)
    (asserts! (<= lease-area (get available-area property)) ERR-INVALID-PARAMETERS)
    (asserts! (<= rent-due-day u31) ERR-INVALID-PARAMETERS)
    
    ;; Create lease agreement
    (map-set lease-agreements
      {lease-id: lease-id}
      {
        property-id: property-id,
        tenant-id: tenant-id,
        landlord: tx-sender,
        lease-area: lease-area,
        monthly-rent: monthly-rent,
        security-deposit: security-deposit,
        lease-start-date: lease-start-date,
        lease-end-date: lease-end-date,
        rent-due-day: rent-due-day,
        status: LEASE-STATUS-PENDING,
        terms-and-conditions: terms-and-conditions,
        created-at: stacks-block-height,
        last-modified: stacks-block-height,
        renewal-count: u0
      }
    )
    
    ;; Update property availability
    (map-set properties
      {property-id: property-id}
      (merge property {
        available-area: (- (get available-area property) lease-area),
        is-available: (> (- (get available-area property) lease-area) u0),
        last-updated: stacks-block-height
      })
    )
    
    ;; Update counter
    (var-set lease-counter lease-id)
    
    (print {event: "lease-created", lease-id: lease-id, property-id: property-id, tenant-id: tenant-id})
    (ok lease-id)
  )
)

;; Activate lease agreement
(define-public (activate-lease (lease-id uint))
  (let (
    (lease (unwrap! (map-get? lease-agreements {lease-id: lease-id}) ERR-LEASE-NOT-FOUND))
  )
    (asserts! (is-lease-authorized lease-id tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status lease) LEASE-STATUS-PENDING) ERR-LEASE-NOT-ACTIVE)
    
    ;; Update lease status to active
    (map-set lease-agreements
      {lease-id: lease-id}
      (merge lease {
        status: LEASE-STATUS-ACTIVE,
        last-modified: stacks-block-height
      })
    )
    
    (print {event: "lease-activated", lease-id: lease-id})
    (ok true)
  )
)

;; Process rent payment
(define-public (process-rent-payment (lease-id uint) (payment-amount uint) (payment-method (string-ascii 50)))
  (let (
    (lease (unwrap! (map-get? lease-agreements {lease-id: lease-id}) ERR-LEASE-NOT-FOUND))
    (payment-period (generate-payment-period (get lease-start-date lease) stacks-block-height))
  )
    (asserts! (is-lease-active lease-id) ERR-LEASE-NOT-ACTIVE)
    (asserts! (> payment-amount u0) ERR-INVALID-PARAMETERS)
    
    ;; Create payment record
    (map-set rent-payments
      {lease-id: lease-id, payment-period: payment-period}
      {
        amount-due: (get monthly-rent lease),
        amount-paid: payment-amount,
        due-date: (+ (get lease-start-date lease) (* payment-period u30)),
        payment-date: stacks-block-height,
        status: (if (>= payment-amount (get monthly-rent lease)) PAYMENT-STATUS-PAID PAYMENT-STATUS-PARTIAL),
        late-fees: u0,
        payment-method: payment-method,
        notes: ""
      }
    )
    
    (print {event: "rent-payment-processed", lease-id: lease-id, amount: payment-amount, period: payment-period})
    (ok true)
  )
)

;; Renew lease agreement
(define-public (renew-lease
  (lease-id uint)
  (new-end-date uint)
  (new-monthly-rent uint)
  (updated-terms (string-ascii 500))
)
  (let (
    (lease (unwrap! (map-get? lease-agreements {lease-id: lease-id}) ERR-LEASE-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get landlord lease)) ERR-UNAUTHORIZED)
    (asserts! (> new-end-date (get lease-end-date lease)) ERR-INVALID-PARAMETERS)
    (asserts! (> new-monthly-rent u0) ERR-INVALID-PARAMETERS)
    
    ;; Update lease agreement
    (map-set lease-agreements
      {lease-id: lease-id}
      (merge lease {
        lease-end-date: new-end-date,
        monthly-rent: new-monthly-rent,
        status: LEASE-STATUS-RENEWED,
        terms-and-conditions: updated-terms,
        last-modified: stacks-block-height,
        renewal-count: (+ (get renewal-count lease) u1)
      })
    )
    
    (print {event: "lease-renewed", lease-id: lease-id, new-end-date: new-end-date, new-rent: new-monthly-rent})
    (ok true)
  )
)

;; Terminate lease agreement
(define-public (terminate-lease (lease-id uint) (termination-reason (string-ascii 200)))
  (let (
    (lease (unwrap! (map-get? lease-agreements {lease-id: lease-id}) ERR-LEASE-NOT-FOUND))
    (property (unwrap! (map-get? properties {property-id: (get property-id lease)}) ERR-PROPERTY-NOT-FOUND))
  )
    (asserts! (is-lease-authorized lease-id tx-sender) ERR-UNAUTHORIZED)
    (asserts! (not (is-eq (get status lease) LEASE-STATUS-TERMINATED)) ERR-LEASE-TERMINATED)
    
    ;; Update lease status
    (map-set lease-agreements
      {lease-id: lease-id}
      (merge lease {
        status: LEASE-STATUS-TERMINATED,
        last-modified: stacks-block-height
      })
    )
    
    ;; Update property availability
    (map-set properties
      {property-id: (get property-id lease)}
      (merge property {
        available-area: (+ (get available-area property) (get lease-area lease)),
        is-available: true,
        last-updated: stacks-block-height
      })
    )
    
    (print {event: "lease-terminated", lease-id: lease-id, reason: termination-reason})
    (ok true)
  )
)

;; Read-only functions

;; Get property details
(define-read-only (get-property (property-id uint))
  (map-get? properties {property-id: property-id})
)

;; Get tenant details
(define-read-only (get-tenant (tenant-id uint))
  (map-get? tenants {tenant-id: tenant-id})
)

;; Get lease agreement details
(define-read-only (get-lease (lease-id uint))
  (map-get? lease-agreements {lease-id: lease-id})
)

;; Get rent payment details
(define-read-only (get-rent-payment (lease-id uint) (payment-period uint))
  (map-get? rent-payments {lease-id: lease-id, payment-period: payment-period})
)

;; Get lease modification details
(define-read-only (get-lease-modification (lease-id uint) (modification-id uint))
  (map-get? lease-modifications {lease-id: lease-id, modification-id: modification-id})
)

;; Check if lease is currently active
(define-read-only (check-lease-status (lease-id uint))
  (is-lease-active lease-id)
)

;; Get total properties count
(define-read-only (get-total-properties)
  (var-get property-counter)
)

;; Get total tenants count
(define-read-only (get-total-tenants)
  (var-get tenant-counter)
)

;; Get total leases count
(define-read-only (get-total-leases)
  (var-get lease-counter)
)

