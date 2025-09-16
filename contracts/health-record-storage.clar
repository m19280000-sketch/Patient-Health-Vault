;; title: health-record-storage
;; version: 1.0.0
;; summary: Secure storage for encrypted patient health records with ownership control
;; description: This contract manages encrypted health record storage with patient ownership,
;;              version control, and secure access mechanisms for healthcare data.

;; Error constants
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_INPUT (err u103))
(define-constant ERR_ACCESS_DENIED (err u104))
(define-constant ERR_RECORD_LOCKED (err u105))

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Maximum allowed record size (in bytes)
(define-constant MAX_RECORD_SIZE u10000)

;; Data structures
(define-map patient-records
  { patient: principal, record-id: (string-ascii 64) }
  {
    encrypted-data: (string-utf8 10000),
    data-hash: (buff 32),
    created-at: uint,
    updated-at: uint,
    version: uint,
    is-active: bool,
    access-level: (string-ascii 20),
    metadata: (string-utf8 500)
  }
)

;; Patient profile information
(define-map patient-profiles
  principal
  {
    total-records: uint,
    created-at: uint,
    last-updated: uint,
    is-verified: bool,
    public-key: (buff 33)
  }
)

;; Record access log for audit trail
(define-map access-logs
  { patient: principal, record-id: (string-ascii 64), log-id: uint }
  {
    accessor: principal,
    access-type: (string-ascii 20),
    timestamp: uint,
    success: bool
  }
)

;; Global counters
(define-data-var total-records uint u0)
(define-data-var total-patients uint u0)
(define-data-var log-counter uint u0)

;; Create or register a new patient profile
(define-public (register-patient (public-key (buff 33)))
  (let ((patient tx-sender))
    (asserts! (is-none (map-get? patient-profiles patient)) ERR_ALREADY_EXISTS)
    (asserts! (> (len public-key) u0) ERR_INVALID_INPUT)
    (map-set patient-profiles
      patient
      {
        total-records: u0,
        created-at: stacks-block-height,
        last-updated: stacks-block-height,
        is-verified: false,
        public-key: public-key
      }
    )
    (var-set total-patients (+ (var-get total-patients) u1))
    (ok "Patient registered successfully")
  )
)

;; Store a new health record
(define-public (store-health-record 
    (record-id (string-ascii 64))
    (encrypted-data (string-utf8 10000))
    (data-hash (buff 32))
    (access-level (string-ascii 20))
    (metadata (string-utf8 500))
  )
  (let (
    (patient tx-sender)
    (record-key { patient: patient, record-id: record-id })
  )
    ;; Validation checks
    (asserts! (is-some (map-get? patient-profiles patient)) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? patient-records record-key)) ERR_ALREADY_EXISTS)
    (asserts! (> (len record-id) u0) ERR_INVALID_INPUT)
    (asserts! (> (len encrypted-data) u0) ERR_INVALID_INPUT)
    (asserts! (<= (len encrypted-data) MAX_RECORD_SIZE) ERR_INVALID_INPUT)
    
    ;; Store the health record
    (map-set patient-records
      record-key
      {
        encrypted-data: encrypted-data,
        data-hash: data-hash,
        created-at: stacks-block-height,
        updated-at: stacks-block-height,
        version: u1,
        is-active: true,
        access-level: access-level,
        metadata: metadata
      }
    )
    
    ;; Update patient profile
    (map-set patient-profiles
      patient
      (merge 
        (unwrap! (map-get? patient-profiles patient) ERR_NOT_FOUND)
        { 
          total-records: (+ (get total-records (unwrap! (map-get? patient-profiles patient) ERR_NOT_FOUND)) u1),
          last-updated: stacks-block-height
        }
      )
    )
    
    ;; Update global counter
    (var-set total-records (+ (var-get total-records) u1))
    
    ;; Log the record creation
    (unwrap! (log-record-access patient record-id "CREATE" true) ERR_UNAUTHORIZED)
    
    (ok "Health record stored successfully")
  )
)

;; Update an existing health record
(define-public (update-health-record 
    (record-id (string-ascii 64))
    (encrypted-data (string-utf8 10000))
    (data-hash (buff 32))
    (metadata (string-utf8 500))
  )
  (let (
    (patient tx-sender)
    (record-key { patient: patient, record-id: record-id })
    (existing-record (unwrap! (map-get? patient-records record-key) ERR_NOT_FOUND))
  )
    ;; Validation checks
    (asserts! (get is-active existing-record) ERR_RECORD_LOCKED)
    (asserts! (> (len encrypted-data) u0) ERR_INVALID_INPUT)
    (asserts! (<= (len encrypted-data) MAX_RECORD_SIZE) ERR_INVALID_INPUT)
    
    ;; Update the health record
    (map-set patient-records
      record-key
      (merge existing-record
        {
          encrypted-data: encrypted-data,
          data-hash: data-hash,
          updated-at: stacks-block-height,
          version: (+ (get version existing-record) u1),
          metadata: metadata
        }
      )
    )
    
    ;; Update patient profile
    (map-set patient-profiles
      patient
      (merge 
        (unwrap! (map-get? patient-profiles patient) ERR_NOT_FOUND)
        { last-updated: stacks-block-height }
      )
    )
    
    ;; Log the record update
    (unwrap! (log-record-access patient record-id "UPDATE" true) ERR_UNAUTHORIZED)
    
    (ok "Health record updated successfully")
  )
)

;; Deactivate a health record (soft delete)
(define-public (deactivate-health-record (record-id (string-ascii 64)))
  (let (
    (patient tx-sender)
    (record-key { patient: patient, record-id: record-id })
    (existing-record (unwrap! (map-get? patient-records record-key) ERR_NOT_FOUND))
  )
    (asserts! (get is-active existing-record) ERR_RECORD_LOCKED)
    
    (map-set patient-records
      record-key
      (merge existing-record { is-active: false, updated-at: stacks-block-height })
    )
    
    ;; Log the record deactivation
    (unwrap! (log-record-access patient record-id "DEACTIVATE" true) ERR_UNAUTHORIZED)
    
    (ok "Health record deactivated successfully")
  )
)

;; Log record access for audit trail
(define-private (log-record-access 
    (patient principal)
    (record-id (string-ascii 64))
    (access-type (string-ascii 20))
    (success bool)
  )
  (let ((log-id (+ (var-get log-counter) u1)))
    (map-set access-logs
      { patient: patient, record-id: record-id, log-id: log-id }
      {
        accessor: tx-sender,
        access-type: access-type,
        timestamp: stacks-block-height,
        success: success
      }
    )
    (var-set log-counter log-id)
    (ok log-id)
  )
)

;; Read-only functions

;; Get patient profile information
(define-read-only (get-patient-profile (patient principal))
  (map-get? patient-profiles patient)
)

;; Get health record by patient and record ID
(define-read-only (get-health-record (patient principal) (record-id (string-ascii 64)))
  (let ((record (map-get? patient-records { patient: patient, record-id: record-id })))
    (match record
      some-record (if (get is-active some-record)
                     (some some-record)
                     none)
      none
    )
  )
)

;; Get record metadata only (without encrypted data)
(define-read-only (get-record-metadata (patient principal) (record-id (string-ascii 64)))
  (match (get-health-record patient record-id)
    some-record (some {
      created-at: (get created-at some-record),
      updated-at: (get updated-at some-record),
      version: (get version some-record),
      is-active: (get is-active some-record),
      access-level: (get access-level some-record),
      metadata: (get metadata some-record)
    })
    none
  )
)

;; Verify record integrity using hash
(define-read-only (verify-record-integrity (patient principal) (record-id (string-ascii 64)) (provided-hash (buff 32)))
  (match (get-health-record patient record-id)
    some-record (is-eq (get data-hash some-record) provided-hash)
    false
  )
)

;; Get access log for a specific record
(define-read-only (get-access-log (patient principal) (record-id (string-ascii 64)) (log-id uint))
  (map-get? access-logs { patient: patient, record-id: record-id, log-id: log-id })
)

;; Check if patient is registered
(define-read-only (is-patient-registered (patient principal))
  (is-some (map-get? patient-profiles patient))
)

;; Get total system statistics
(define-read-only (get-system-stats)
  {
    total-records: (var-get total-records),
    total-patients: (var-get total-patients),
    total-logs: (var-get log-counter)
  }
)

;; Administrative functions (contract owner only)

;; Verify a patient profile (admin function)
(define-public (verify-patient (patient principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? patient-profiles patient)) ERR_NOT_FOUND)
    
    (map-set patient-profiles
      patient
      (merge 
        (unwrap! (map-get? patient-profiles patient) ERR_NOT_FOUND)
        { is-verified: true, last-updated: stacks-block-height }
      )
    )
    
    (ok "Patient verified successfully")
  )
)

;; Emergency access function for critical situations
(define-public (emergency-access-record (patient principal) (record-id (string-ascii 64)))
  (let ((record (get-health-record patient record-id)))
    ;; This function would integrate with emergency-access contract
    ;; For now, it logs the emergency access attempt
    (unwrap! (log-record-access patient record-id "EMERGENCY" (is-some record)) ERR_UNAUTHORIZED)
    (match record
      some-record (ok some-record)
      ERR_NOT_FOUND
    )
  )
)
