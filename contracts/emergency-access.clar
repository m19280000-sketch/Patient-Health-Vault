;; title: emergency-access
;; version: 1.0.0
;; summary: Provide emergency medical information to verified first responders
;; description: This contract manages emergency medical information access for first responders
;;              during critical situations while maintaining audit trails and security.

;; Error constants
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_NOT_FOUND (err u301))
(define-constant ERR_ALREADY_EXISTS (err u302))
(define-constant ERR_INVALID_INPUT (err u303))
(define-constant ERR_NOT_EMERGENCY (err u304))
(define-constant ERR_RESPONDER_NOT_VERIFIED (err u305))
(define-constant ERR_EMERGENCY_EXPIRED (err u306))

;; Emergency responder types
(define-constant RESPONDER_EMT "EMT")
(define-constant RESPONDER_PARAMEDIC "PARAMEDIC")
(define-constant RESPONDER_NURSE "NURSE")
(define-constant RESPONDER_DOCTOR "DOCTOR")
(define-constant RESPONDER_FIREFIGHTER "FIREFIGHTER")
(define-constant RESPONDER_POLICE "POLICE")

;; Emergency status
(define-constant EMERGENCY_ACTIVE "ACTIVE")
(define-constant EMERGENCY_RESOLVED "RESOLVED")
(define-constant EMERGENCY_ESCALATED "ESCALATED")

;; Emergency access window (1 hour in blocks ~6 blocks)
(define-constant EMERGENCY_ACCESS_DURATION u6)

;; Maximum emergency info size
(define-constant MAX_EMERGENCY_INFO_SIZE u2000)

;; Data structures

;; Emergency responder registry
(define-map emergency-responders
  principal
  {
    responder-id: (string-ascii 50),
    name: (string-utf8 100),
    responder-type: (string-ascii 20),
    organization: (string-utf8 100),
    license-number: (string-ascii 50),
    verified: bool,
    active: bool,
    registration-date: uint,
    last-verification: uint
  }
)

;; Patient emergency medical information
(define-map emergency-medical-info
  principal
  {
    blood-type: (string-ascii 5),
    allergies: (string-utf8 500),
    medications: (string-utf8 500),
    medical-conditions: (string-utf8 500),
    emergency-contacts: (string-utf8 300),
    additional-notes: (string-utf8 300),
    last-updated: uint,
    is-active: bool
  }
)

;; Active emergency situations
(define-map emergency-situations
  { patient: principal, emergency-id: (string-ascii 64) }
  {
    responder: principal,
    status: (string-ascii 20),
    started-at: uint,
    expires-at: uint,
    location: (string-utf8 200),
    situation-type: (string-ascii 50),
    notes: (string-utf8 500)
  }
)

;; Emergency access log for audit trail
(define-map emergency-access-logs
  { patient: principal, log-id: uint }
  {
    responder: principal,
    emergency-id: (string-ascii 64),
    access-time: uint,
    information-accessed: (string-ascii 100),
    situation-type: (string-ascii 50),
    authorized: bool
  }
)

;; Global counters
(define-data-var total-responders uint u0)
(define-data-var total-emergencies uint u0)
(define-data-var emergency-log-counter uint u0)

;; Emergency responder management

;; Register as emergency responder
(define-public (register-responder
    (responder-id (string-ascii 50))
    (name (string-utf8 100))
    (responder-type (string-ascii 20))
    (organization (string-utf8 100))
    (license-number (string-ascii 50))
  )
  (let ((responder tx-sender))
    (asserts! (is-none (map-get? emergency-responders responder)) ERR_ALREADY_EXISTS)
    (asserts! (> (len responder-id) u0) ERR_INVALID_INPUT)
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len license-number) u0) ERR_INVALID_INPUT)
    (asserts! (or (is-eq responder-type RESPONDER_EMT)
                  (or (is-eq responder-type RESPONDER_PARAMEDIC)
                      (or (is-eq responder-type RESPONDER_NURSE)
                          (or (is-eq responder-type RESPONDER_DOCTOR)
                              (or (is-eq responder-type RESPONDER_FIREFIGHTER)
                                  (is-eq responder-type RESPONDER_POLICE)))))) ERR_INVALID_INPUT)
    
    (map-set emergency-responders
      responder
      {
        responder-id: responder-id,
        name: name,
        responder-type: responder-type,
        organization: organization,
        license-number: license-number,
        verified: false,
        active: false,
        registration-date: stacks-block-height,
        last-verification: u0
      }
    )
    
    (var-set total-responders (+ (var-get total-responders) u1))
    (ok "Emergency responder registered successfully")
  )
)

;; Patient emergency information management

;; Set or update emergency medical information
(define-public (set-emergency-info
    (blood-type (string-ascii 5))
    (allergies (string-utf8 500))
    (medications (string-utf8 500))
    (medical-conditions (string-utf8 500))
    (emergency-contacts (string-utf8 300))
    (additional-notes (string-utf8 300))
  )
  (let ((patient tx-sender))
    (asserts! (> (len blood-type) u0) ERR_INVALID_INPUT)
    (asserts! (> (len emergency-contacts) u0) ERR_INVALID_INPUT)
    
    (map-set emergency-medical-info
      patient
      {
        blood-type: blood-type,
        allergies: allergies,
        medications: medications,
        medical-conditions: medical-conditions,
        emergency-contacts: emergency-contacts,
        additional-notes: additional-notes,
        last-updated: stacks-block-height,
        is-active: true
      }
    )
    
    (ok "Emergency medical information updated successfully")
  )
)

;; Deactivate emergency information (privacy control)
(define-public (deactivate-emergency-info)
  (let (
    (patient tx-sender)
    (existing-info (unwrap! (map-get? emergency-medical-info patient) ERR_NOT_FOUND))
  )
    (map-set emergency-medical-info
      patient
      (merge existing-info { is-active: false, last-updated: stacks-block-height })
    )
    
    (ok "Emergency medical information deactivated")
  )
)

;; Emergency access functions

;; Declare emergency situation and gain access
(define-public (declare-emergency
    (patient principal)
    (emergency-id (string-ascii 64))
    (location (string-utf8 200))
    (situation-type (string-ascii 50))
    (notes (string-utf8 500))
  )
  (let (
    (responder tx-sender)
    (emergency-key { patient: patient, emergency-id: emergency-id })
    (responder-info (unwrap! (map-get? emergency-responders responder) ERR_RESPONDER_NOT_VERIFIED))
    (expires-at (+ stacks-block-height EMERGENCY_ACCESS_DURATION))
  )
    ;; Validation checks
    (asserts! (get verified responder-info) ERR_RESPONDER_NOT_VERIFIED)
    (asserts! (get active responder-info) ERR_RESPONDER_NOT_VERIFIED)
    (asserts! (is-none (map-get? emergency-situations emergency-key)) ERR_ALREADY_EXISTS)
    (asserts! (> (len emergency-id) u0) ERR_INVALID_INPUT)
    (asserts! (> (len location) u0) ERR_INVALID_INPUT)
    (asserts! (> (len situation-type) u0) ERR_INVALID_INPUT)
    
    ;; Check if patient has emergency info available
    (asserts! (is-some (map-get? emergency-medical-info patient)) ERR_NOT_FOUND)
    
    ;; Create emergency situation
    (map-set emergency-situations
      emergency-key
      {
        responder: responder,
        status: EMERGENCY_ACTIVE,
        started-at: stacks-block-height,
        expires-at: expires-at,
        location: location,
        situation-type: situation-type,
        notes: notes
      }
    )
    
    ;; Log the emergency declaration
    (unwrap! (log-emergency-access patient responder emergency-id "EMERGENCY_DECLARED" situation-type true) ERR_UNAUTHORIZED)
    
    (var-set total-emergencies (+ (var-get total-emergencies) u1))
    (ok "Emergency declared successfully")
  )
)

;; Access emergency medical information during active emergency
(define-public (access-emergency-info
    (patient principal)
    (emergency-id (string-ascii 64))
  )
  (let (
    (responder tx-sender)
    (emergency-key { patient: patient, emergency-id: emergency-id })
    (emergency-situation (unwrap! (map-get? emergency-situations emergency-key) ERR_NOT_FOUND))
    (patient-info (unwrap! (map-get? emergency-medical-info patient) ERR_NOT_FOUND))
  )
    ;; Validation checks
    (asserts! (is-eq (get responder emergency-situation) responder) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status emergency-situation) EMERGENCY_ACTIVE) ERR_NOT_EMERGENCY)
    (asserts! (> (get expires-at emergency-situation) stacks-block-height) ERR_EMERGENCY_EXPIRED)
    (asserts! (get is-active patient-info) ERR_NOT_FOUND)
    
    ;; Log the information access
    (unwrap! (log-emergency-access patient responder emergency-id "INFO_ACCESSED" 
                                   (get situation-type emergency-situation) true) ERR_UNAUTHORIZED)
    
    ;; Return emergency medical information
    (ok {
      blood-type: (get blood-type patient-info),
      allergies: (get allergies patient-info),
      medications: (get medications patient-info),
      medical-conditions: (get medical-conditions patient-info),
      emergency-contacts: (get emergency-contacts patient-info),
      additional-notes: (get additional-notes patient-info),
      situation: {
        location: (get location emergency-situation),
        situation-type: (get situation-type emergency-situation),
        started-at: (get started-at emergency-situation)
      }
    })
  )
)

;; Resolve emergency situation
(define-public (resolve-emergency
    (patient principal)
    (emergency-id (string-ascii 64))
    (resolution-notes (string-utf8 500))
  )
  (let (
    (responder tx-sender)
    (emergency-key { patient: patient, emergency-id: emergency-id })
    (emergency-situation (unwrap! (map-get? emergency-situations emergency-key) ERR_NOT_FOUND))
  )
    ;; Validation checks
    (asserts! (is-eq (get responder emergency-situation) responder) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status emergency-situation) EMERGENCY_ACTIVE) ERR_NOT_EMERGENCY)
    
    ;; Update emergency status
    (map-set emergency-situations
      emergency-key
      (merge emergency-situation {
        status: EMERGENCY_RESOLVED,
        notes: u"Emergency resolved"
      })
    )
    
    ;; Log the emergency resolution
    (unwrap! (log-emergency-access patient responder emergency-id "EMERGENCY_RESOLVED" 
                                   (get situation-type emergency-situation) true) ERR_UNAUTHORIZED)
    
    (ok "Emergency situation resolved successfully")
  )
)

;; Private functions

;; Log emergency access for audit trail
(define-private (log-emergency-access
    (patient principal)
    (responder principal)
    (emergency-id (string-ascii 64))
    (access-type (string-ascii 100))
    (situation-type (string-ascii 50))
    (authorized bool)
  )
  (let ((log-id (+ (var-get emergency-log-counter) u1)))
    (map-set emergency-access-logs
      { patient: patient, log-id: log-id }
      {
        responder: responder,
        emergency-id: emergency-id,
        access-time: stacks-block-height,
        information-accessed: access-type,
        situation-type: situation-type,
        authorized: authorized
      }
    )
    (var-set emergency-log-counter log-id)
    (ok log-id)
  )
)

;; Read-only functions

;; Get emergency responder information
(define-read-only (get-responder-info (responder principal))
  (map-get? emergency-responders responder)
)

;; Check if responder is verified and active
(define-read-only (is-responder-authorized (responder principal))
  (match (map-get? emergency-responders responder)
    some-responder (and (get verified some-responder) (get active some-responder))
    false
  )
)

;; Get patient emergency information (only basic info for privacy)
(define-read-only (has-emergency-info (patient principal))
  (match (map-get? emergency-medical-info patient)
    some-info (get is-active some-info)
    false
  )
)

;; Get emergency situation details
(define-read-only (get-emergency-situation (patient principal) (emergency-id (string-ascii 64)))
  (map-get? emergency-situations { patient: patient, emergency-id: emergency-id })
)

;; Check if emergency is currently active
(define-read-only (is-emergency-active (patient principal) (emergency-id (string-ascii 64)))
  (match (get-emergency-situation patient emergency-id)
    some-emergency (and 
                     (is-eq (get status some-emergency) EMERGENCY_ACTIVE)
                     (> (get expires-at some-emergency) stacks-block-height))
    false
  )
)

;; Get emergency access log
(define-read-only (get-emergency-log (patient principal) (log-id uint))
  (map-get? emergency-access-logs { patient: patient, log-id: log-id })
)

;; Get system statistics
(define-read-only (get-emergency-stats)
  {
    total-responders: (var-get total-responders),
    total-emergencies: (var-get total-emergencies),
    total-access-logs: (var-get emergency-log-counter)
  }
)

;; Administrative functions (would be controlled by governance or multi-sig)

;; Verify emergency responder credentials
(define-public (verify-responder (responder principal))
  (let ((responder-info (unwrap! (map-get? emergency-responders responder) ERR_NOT_FOUND)))
    ;; In production, this would have proper admin controls
    ;; For now, simplified verification process
    (asserts! (is-some (map-get? emergency-responders tx-sender)) ERR_UNAUTHORIZED)
    
    (map-set emergency-responders
      responder
      (merge responder-info {
        verified: true,
        active: true,
        last-verification: stacks-block-height
      })
    )
    
    (ok "Emergency responder verified and activated")
  )
)

;; Suspend emergency responder access
(define-public (suspend-responder (responder principal) (reason (string-utf8 200)))
  (let ((responder-info (unwrap! (map-get? emergency-responders responder) ERR_NOT_FOUND)))
    ;; Emergency suspension capability
    (asserts! (is-some (map-get? emergency-responders tx-sender)) ERR_UNAUTHORIZED)
    
    (map-set emergency-responders
      responder
      (merge responder-info { active: false, last-verification: stacks-block-height })
    )
    
    (ok "Emergency responder access suspended")
  )
)

;; Emergency override for critical situations (admin function)
(define-public (emergency-override-access (patient principal))
  (let ((patient-info (unwrap! (map-get? emergency-medical-info patient) ERR_NOT_FOUND)))
    ;; Critical override - should be heavily logged and restricted
    (asserts! (is-some (map-get? emergency-responders tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (get is-active patient-info) ERR_NOT_FOUND)
    
    ;; Log the override access
    (unwrap! (log-emergency-access patient tx-sender "OVERRIDE" "CRITICAL_OVERRIDE" "CRITICAL" true) ERR_UNAUTHORIZED)
    
    ;; Return limited emergency info
    (ok {
      blood-type: (get blood-type patient-info),
      allergies: (get allergies patient-info),
      medications: (get medications patient-info),
      emergency-contacts: (get emergency-contacts patient-info)
    })
  )
)
