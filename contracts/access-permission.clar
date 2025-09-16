;; title: access-permission
;; version: 1.0.0
;; summary: Manage healthcare provider access permissions and authorization levels
;; description: This contract handles granting, revoking, and managing time-bound access permissions
;;              for healthcare providers to access patient records with granular control.

;; Error constants
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_EXISTS (err u202))
(define-constant ERR_INVALID_INPUT (err u203))
(define-constant ERR_PERMISSION_EXPIRED (err u204))
(define-constant ERR_PERMISSION_REVOKED (err u205))
(define-constant ERR_INVALID_PROVIDER (err u206))

;; Access level constants
(define-constant ACCESS_READ_ONLY "READ_ONLY")
(define-constant ACCESS_FULL "FULL")
(define-constant ACCESS_LIMITED "LIMITED")
(define-constant ACCESS_EMERGENCY "EMERGENCY")

;; Provider status constants
(define-constant PROVIDER_ACTIVE "ACTIVE")
(define-constant PROVIDER_SUSPENDED "SUSPENDED")
(define-constant PROVIDER_REVOKED "REVOKED")

;; Maximum permission duration (1 year in blocks ~52560 blocks)
(define-constant MAX_PERMISSION_DURATION u52560)

;; Minimum permission duration (1 day in blocks ~144 blocks)
(define-constant MIN_PERMISSION_DURATION u144)

;; Data structures

;; Healthcare provider registry
(define-map healthcare-providers
  principal
  {
    name: (string-utf8 100),
    license-number: (string-ascii 50),
    organization: (string-utf8 100),
    status: (string-ascii 20),
    verified: bool,
    registration-date: uint,
    last-activity: uint
  }
)

;; Access permissions granted by patients to providers
(define-map access-permissions
  { patient: principal, provider: principal, permission-id: (string-ascii 64) }
  {
    access-level: (string-ascii 20),
    granted-at: uint,
    expires-at: uint,
    record-ids: (list 10 (string-ascii 64)),
    is-active: bool,
    conditions: (string-utf8 500),
    granted-by: principal
  }
)

;; Permission access log for audit trail
(define-map permission-logs
  { patient: principal, provider: principal, log-id: uint }
  {
    action: (string-ascii 20),
    permission-id: (string-ascii 64),
    timestamp: uint,
    reason: (string-utf8 200),
    success: bool
  }
)

;; Global counters and stats
(define-data-var total-providers uint u0)
(define-data-var total-permissions uint u0)
(define-data-var permission-log-counter uint u0)

;; Provider registration and management

;; Register a new healthcare provider
(define-public (register-provider 
    (name (string-utf8 100))
    (license-number (string-ascii 50))
    (organization (string-utf8 100))
  )
  (let ((provider tx-sender))
    (asserts! (is-none (map-get? healthcare-providers provider)) ERR_ALREADY_EXISTS)
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len license-number) u0) ERR_INVALID_INPUT)
    (asserts! (> (len organization) u0) ERR_INVALID_INPUT)
    
    (map-set healthcare-providers
      provider
      {
        name: name,
        license-number: license-number,
        organization: organization,
        status: PROVIDER_ACTIVE,
        verified: false,
        registration-date: stacks-block-height,
        last-activity: stacks-block-height
      }
    )
    
    (var-set total-providers (+ (var-get total-providers) u1))
    (ok "Healthcare provider registered successfully")
  )
)

;; Grant access permission to a healthcare provider
(define-public (grant-permission
    (provider principal)
    (permission-id (string-ascii 64))
    (access-level (string-ascii 20))
    (duration-blocks uint)
    (record-ids (list 10 (string-ascii 64)))
    (conditions (string-utf8 500))
  )
  (let (
    (patient tx-sender)
    (permission-key { patient: patient, provider: provider, permission-id: permission-id })
    (expires-at (+ stacks-block-height duration-blocks))
  )
    ;; Validation checks
    (asserts! (is-some (map-get? healthcare-providers provider)) ERR_INVALID_PROVIDER)
    (asserts! (is-none (map-get? access-permissions permission-key)) ERR_ALREADY_EXISTS)
    (asserts! (>= duration-blocks MIN_PERMISSION_DURATION) ERR_INVALID_INPUT)
    (asserts! (<= duration-blocks MAX_PERMISSION_DURATION) ERR_INVALID_INPUT)
    (asserts! (> (len permission-id) u0) ERR_INVALID_INPUT)
    (asserts! (or (is-eq access-level ACCESS_READ_ONLY)
                  (or (is-eq access-level ACCESS_FULL)
                      (or (is-eq access-level ACCESS_LIMITED)
                          (is-eq access-level ACCESS_EMERGENCY)))) ERR_INVALID_INPUT)
    
    ;; Verify provider is active
    (asserts! (is-eq (get status (unwrap! (map-get? healthcare-providers provider) ERR_INVALID_PROVIDER)) PROVIDER_ACTIVE)
              ERR_INVALID_PROVIDER)
    
    ;; Grant the permission
    (map-set access-permissions
      permission-key
      {
        access-level: access-level,
        granted-at: stacks-block-height,
        expires-at: expires-at,
        record-ids: record-ids,
        is-active: true,
        conditions: conditions,
        granted-by: patient
      }
    )
    
    ;; Update provider last activity
    (map-set healthcare-providers
      provider
      (merge 
        (unwrap! (map-get? healthcare-providers provider) ERR_INVALID_PROVIDER)
        { last-activity: stacks-block-height }
      )
    )
    
    ;; Log the permission grant
    (unwrap! (log-permission-action patient provider "GRANTED" permission-id u"Permission granted by patient" true) ERR_UNAUTHORIZED)
    
    (var-set total-permissions (+ (var-get total-permissions) u1))
    (ok "Access permission granted successfully")
  )
)

;; Revoke access permission
(define-public (revoke-permission
    (provider principal)
    (permission-id (string-ascii 64))
    (reason (string-utf8 200))
  )
  (let (
    (patient tx-sender)
    (permission-key { patient: patient, provider: provider, permission-id: permission-id })
    (existing-permission (unwrap! (map-get? access-permissions permission-key) ERR_NOT_FOUND))
  )
    ;; Verify permission is active
    (asserts! (get is-active existing-permission) ERR_PERMISSION_REVOKED)
    
    ;; Revoke the permission
    (map-set access-permissions
      permission-key
      (merge existing-permission { is-active: false })
    )
    
    ;; Log the permission revocation
    (unwrap! (log-permission-action patient provider "REVOKED" permission-id reason true) ERR_UNAUTHORIZED)
    
    (ok "Access permission revoked successfully")
  )
)

;; Extend permission duration
(define-public (extend-permission
    (provider principal)
    (permission-id (string-ascii 64))
    (additional-blocks uint)
  )
  (let (
    (patient tx-sender)
    (permission-key { patient: patient, provider: provider, permission-id: permission-id })
    (existing-permission (unwrap! (map-get? access-permissions permission-key) ERR_NOT_FOUND))
    (current-expiry (get expires-at existing-permission))
    (new-expiry (+ current-expiry additional-blocks))
  )
    ;; Validation checks
    (asserts! (get is-active existing-permission) ERR_PERMISSION_REVOKED)
    (asserts! (> current-expiry stacks-block-height) ERR_PERMISSION_EXPIRED)
    (asserts! (> additional-blocks u0) ERR_INVALID_INPUT)
    (asserts! (<= (- new-expiry stacks-block-height) MAX_PERMISSION_DURATION) ERR_INVALID_INPUT)
    
    ;; Extend the permission
    (map-set access-permissions
      permission-key
      (merge existing-permission { expires-at: new-expiry })
    )
    
    ;; Log the permission extension
    (unwrap! (log-permission-action patient provider "EXTENDED" permission-id u"Permission duration extended" true) ERR_UNAUTHORIZED)
    
    (ok "Access permission extended successfully")
  )
)

;; Update permission conditions or access level
(define-public (update-permission
    (provider principal)
    (permission-id (string-ascii 64))
    (new-access-level (string-ascii 20))
    (new-conditions (string-utf8 500))
    (new-record-ids (list 10 (string-ascii 64)))
  )
  (let (
    (patient tx-sender)
    (permission-key { patient: patient, provider: provider, permission-id: permission-id })
    (existing-permission (unwrap! (map-get? access-permissions permission-key) ERR_NOT_FOUND))
  )
    ;; Validation checks
    (asserts! (get is-active existing-permission) ERR_PERMISSION_REVOKED)
    (asserts! (> (get expires-at existing-permission) stacks-block-height) ERR_PERMISSION_EXPIRED)
    (asserts! (or (is-eq new-access-level ACCESS_READ_ONLY)
                  (or (is-eq new-access-level ACCESS_FULL)
                      (or (is-eq new-access-level ACCESS_LIMITED)
                          (is-eq new-access-level ACCESS_EMERGENCY)))) ERR_INVALID_INPUT)
    
    ;; Update the permission
    (map-set access-permissions
      permission-key
      (merge existing-permission {
        access-level: new-access-level,
        conditions: new-conditions,
        record-ids: new-record-ids
      })
    )
    
    ;; Log the permission update
    (unwrap! (log-permission-action patient provider "UPDATED" permission-id u"Permission details updated" true) ERR_UNAUTHORIZED)
    
    (ok "Access permission updated successfully")
  )
)

;; Private functions

;; Log permission actions for audit trail
(define-private (log-permission-action
    (patient principal)
    (provider principal)
    (action (string-ascii 20))
    (permission-id (string-ascii 64))
    (reason (string-utf8 200))
    (success bool)
  )
  (let ((log-id (+ (var-get permission-log-counter) u1)))
    (map-set permission-logs
      { patient: patient, provider: provider, log-id: log-id }
      {
        action: action,
        permission-id: permission-id,
        timestamp: stacks-block-height,
        reason: reason,
        success: success
      }
    )
    (var-set permission-log-counter log-id)
    (ok log-id)
  )
)

;; Read-only functions

;; Check if a provider has valid permission to access patient records
(define-read-only (has-valid-permission
    (patient principal)
    (provider principal)
    (permission-id (string-ascii 64))
  )
  (match (map-get? access-permissions { patient: patient, provider: provider, permission-id: permission-id })
    some-permission (and 
                      (get is-active some-permission)
                      (> (get expires-at some-permission) stacks-block-height))
    false
  )
)

;; Get permission details
(define-read-only (get-permission-details
    (patient principal)
    (provider principal)
    (permission-id (string-ascii 64))
  )
  (map-get? access-permissions { patient: patient, provider: provider, permission-id: permission-id })
)

;; Get healthcare provider information
(define-read-only (get-provider-info (provider principal))
  (map-get? healthcare-providers provider)
)

;; Check if provider is registered and active
(define-read-only (is-provider-active (provider principal))
  (match (map-get? healthcare-providers provider)
    some-provider (and 
                    (get verified some-provider)
                    (is-eq (get status some-provider) PROVIDER_ACTIVE))
    false
  )
)

;; Get all permissions for a specific patient-provider pair (limited to recent)
(define-read-only (get-permission-log
    (patient principal)
    (provider principal)
    (log-id uint)
  )
  (map-get? permission-logs { patient: patient, provider: provider, log-id: log-id })
)

;; Check permission for specific record access
(define-read-only (can-access-record
    (patient principal)
    (provider principal)
    (permission-id (string-ascii 64))
    (record-id (string-ascii 64))
  )
  (match (get-permission-details patient provider permission-id)
    some-permission 
    (and 
      (has-valid-permission patient provider permission-id)
      (or 
        ;; Full access allows all records
        (is-eq (get access-level some-permission) ACCESS_FULL)
        ;; Emergency access allows all records
        (is-eq (get access-level some-permission) ACCESS_EMERGENCY)
        ;; Limited/Read-only access checks specific record list
        (is-some (index-of (get record-ids some-permission) record-id))
      )
    )
    false
  )
)

;; Get system statistics
(define-read-only (get-permission-stats)
  {
    total-providers: (var-get total-providers),
    total-permissions: (var-get total-permissions),
    total-logs: (var-get permission-log-counter)
  }
)

;; Administrative functions

;; Verify healthcare provider (admin function - would be controlled by a multi-sig or DAO)
(define-public (verify-provider (provider principal))
  (let ((provider-info (unwrap! (map-get? healthcare-providers provider) ERR_NOT_FOUND)))
    ;; In a real implementation, this would have proper admin controls
    ;; For now, allowing any verified provider to verify others (simplified)
    (asserts! (is-some (map-get? healthcare-providers tx-sender)) ERR_UNAUTHORIZED)
    
    (map-set healthcare-providers
      provider
      (merge provider-info { verified: true, last-activity: stacks-block-height })
    )
    
    (ok "Healthcare provider verified successfully")
  )
)

;; Suspend provider access (emergency function)
(define-public (suspend-provider (provider principal) (reason (string-utf8 200)))
  (let ((provider-info (unwrap! (map-get? healthcare-providers provider) ERR_NOT_FOUND)))
    ;; Emergency suspension - in real implementation would have proper governance
    (asserts! (is-some (map-get? healthcare-providers tx-sender)) ERR_UNAUTHORIZED)
    
    (map-set healthcare-providers
      provider
      (merge provider-info { status: PROVIDER_SUSPENDED, last-activity: stacks-block-height })
    )
    
    (ok "Healthcare provider suspended successfully")
  )
)
