;; reviewer-matrix-inverter
;; Assigns reviewers who cannot see the repo they're reviewing
;; Creates an inverse permission matrix where access and review rights are mutually exclusive

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-reviewer (err u104))
(define-constant err-cannot-review-visible (err u105))
(define-constant err-invalid-status (err u106))
(define-constant err-pool-full (err u107))

;; Maximum pool size
(define-constant max-pool-size u50)

;; Data Variables
(define-data-var next-repo-id uint u1)
(define-data-var next-review-id uint u1)
(define-data-var total-reviewers uint u0)

;; Data Maps
;; Repository tracking with visibility status
(define-map repositories
  { repo-id: uint }
  {
    owner: principal,
    name: (string-ascii 64),
    visibility-level: uint,
    active: bool,
    created-at: uint
  }
)

;; Repository access - tracks who CAN see the repo
(define-map repo-access
  { repo-id: uint, user: principal }
  { can-view: bool, access-level: uint }
)

;; Reviewer assignments - tracks who CANNOT see but CAN review
(define-map reviewer-assignments
  { repo-id: uint, reviewer: principal }
  {
    assigned: bool,
    review-count: uint,
    inverse-permission: bool
  }
)

;; Review records
(define-map reviews
  { review-id: uint }
  {
    repo-id: uint,
    reviewer: principal,
    status: (string-ascii 20),
    submitted-at: uint,
    verified-inverse: bool
  }
)

;; Reviewer pool for each repo
(define-map reviewer-pools
  { repo-id: uint }
  { pool-size: uint, active-reviewers: uint }
)

;; Visibility matrix - tracks inverse relationships
(define-map visibility-matrix
  { user: principal }
  { total-repos: uint, accessible-repos: uint, review-repos: uint }
)

;; Permission dependencies - circular tracking
(define-map permission-chains
  { from-user: principal, to-user: principal }
  { dependency-type: (string-ascii 32), active: bool }
)

;; Public Functions

;; Register a new repository
(define-public (register-repository (name (string-ascii 64)) (visibility-level uint))
  (let
    (
      (repo-id (var-get next-repo-id))
      (caller tx-sender)
    )
    (asserts! (> (len name) u0) err-not-found)
    (map-set repositories
      { repo-id: repo-id }
      {
        owner: caller,
        name: name,
        visibility-level: visibility-level,
        active: true,
        created-at: stacks-block-height
      }
    )
    ;; Grant owner access
    (map-set repo-access
      { repo-id: repo-id, user: caller }
      { can-view: true, access-level: u5 }
    )
    ;; Initialize reviewer pool
    (map-set reviewer-pools
      { repo-id: repo-id }
      { pool-size: u0, active-reviewers: u0 }
    )
    ;; Update visibility matrix
    (update-visibility-matrix caller)
    (var-set next-repo-id (+ repo-id u1))
    (ok repo-id)
  )
)

;; Grant access to a user (making them ineligible as reviewer)
(define-public (grant-access (repo-id uint) (user principal))
  (let
    (
      (repo (unwrap! (map-get? repositories { repo-id: repo-id }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get owner repo)) err-owner-only)
    (asserts! (get active repo) err-invalid-status)
    
    ;; Remove from reviewers if assigned
    (map-delete reviewer-assignments { repo-id: repo-id, reviewer: user })
    
    ;; Grant access
    (map-set repo-access
      { repo-id: repo-id, user: user }
      { can-view: true, access-level: u3 }
    )
    (update-visibility-matrix user)
    (ok true)
  )
)

;; Assign reviewer (must NOT have access to repo)
(define-public (assign-reviewer (repo-id uint) (reviewer principal))
  (let
    (
      (repo (unwrap! (map-get? repositories { repo-id: repo-id }) err-not-found))
      (caller tx-sender)
      (has-access (default-to false (get can-view (map-get? repo-access { repo-id: repo-id, user: reviewer }))))
      (pool (unwrap! (map-get? reviewer-pools { repo-id: repo-id }) err-not-found))
    )
    (asserts! (is-eq caller (get owner repo)) err-owner-only)
    (asserts! (not has-access) err-cannot-review-visible)
    (asserts! (< (get pool-size pool) max-pool-size) err-pool-full)
    
    ;; Assign reviewer with inverse permission
    (map-set reviewer-assignments
      { repo-id: repo-id, reviewer: reviewer }
      {
        assigned: true,
        review-count: u0,
        inverse-permission: true
      }
    )
    
    ;; Update pool
    (map-set reviewer-pools
      { repo-id: repo-id }
      {
        pool-size: (+ (get pool-size pool) u1),
        active-reviewers: (+ (get active-reviewers pool) u1)
      }
    )
    
    (var-set total-reviewers (+ (var-get total-reviewers) u1))
    (update-visibility-matrix reviewer)
    (ok true)
  )
)

;; Submit a review (can only be done if reviewer has no access)
(define-public (submit-review (repo-id uint) (status (string-ascii 20)))
  (let
    (
      (reviewer tx-sender)
      (review-id (var-get next-review-id))
      (assignment (unwrap! (map-get? reviewer-assignments { repo-id: repo-id, reviewer: reviewer }) err-unauthorized))
      (has-access (default-to false (get can-view (map-get? repo-access { repo-id: repo-id, user: reviewer }))))
    )
    (asserts! (get assigned assignment) err-unauthorized)
    (asserts! (not has-access) err-cannot-review-visible)
    (asserts! (get inverse-permission assignment) err-invalid-reviewer)
    
    ;; Record review
    (map-set reviews
      { review-id: review-id }
      {
        repo-id: repo-id,
        reviewer: reviewer,
        status: status,
        submitted-at: stacks-block-height,
        verified-inverse: true
      }
    )
    
    ;; Update review count
    (map-set reviewer-assignments
      { repo-id: repo-id, reviewer: reviewer }
      (merge assignment { review-count: (+ (get review-count assignment) u1) })
    )
    
    (var-set next-review-id (+ review-id u1))
    (ok review-id)
  )
)

;; Create permission dependency between users
(define-public (create-dependency (to-user principal) (dependency-type (string-ascii 32)))
  (let
    (
      (from-user tx-sender)
    )
    (map-set permission-chains
      { from-user: from-user, to-user: to-user }
      { dependency-type: dependency-type, active: true }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get repository details
(define-read-only (get-repository (repo-id uint))
  (map-get? repositories { repo-id: repo-id })
)

;; Check if user has access to repo
(define-read-only (has-access (repo-id uint) (user principal))
  (default-to false (get can-view (map-get? repo-access { repo-id: repo-id, user: user })))
)

;; Check if user is assigned as reviewer
(define-read-only (is-reviewer (repo-id uint) (user principal))
  (default-to false (get assigned (map-get? reviewer-assignments { repo-id: repo-id, reviewer: user })))
)

;; Verify inverse permission (reviewer has no access)
(define-read-only (verify-inverse-permission (repo-id uint) (user principal))
  (let
    (
      (is-assigned (is-reviewer repo-id user))
      (has-view-access (has-access repo-id user))
    )
    (and is-assigned (not has-view-access))
  )
)

;; Get review details
(define-read-only (get-review (review-id uint))
  (map-get? reviews { review-id: review-id })
)

;; Get reviewer pool info
(define-read-only (get-reviewer-pool (repo-id uint))
  (map-get? reviewer-pools { repo-id: repo-id })
)

;; Get visibility matrix for user
(define-read-only (get-visibility-matrix (user principal))
  (map-get? visibility-matrix { user: user })
)

;; Check permission dependency
(define-read-only (get-dependency (from-user principal) (to-user principal))
  (map-get? permission-chains { from-user: from-user, to-user: to-user })
)

;; Get total stats
(define-read-only (get-stats)
  {
    total-repos: (- (var-get next-repo-id) u1),
    total-reviews: (- (var-get next-review-id) u1),
    total-reviewers: (var-get total-reviewers)
  }
)

;; Private Functions

;; Update visibility matrix for user
(define-private (update-visibility-matrix (user principal))
  (let
    (
      (current (default-to 
        { total-repos: u0, accessible-repos: u0, review-repos: u0 }
        (map-get? visibility-matrix { user: user })
      ))
    )
    (map-set visibility-matrix
      { user: user }
      {
        total-repos: (+ (get total-repos current) u1),
        accessible-repos: (get accessible-repos current),
        review-repos: (get review-repos current)
      }
    )
    true
  )
)

;; title: reviewer-matrix-inverter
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

