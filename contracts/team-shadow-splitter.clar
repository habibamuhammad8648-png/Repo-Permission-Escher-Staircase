;; team-shadow-splitter
;; Creates subteams that overlap but never intersect
;; Implements shadow team mechanics where membership exists in multiple dimensions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-invalid-team (err u204))
(define-constant err-member-limit (err u205))
(define-constant err-shadow-conflict (err u206))
(define-constant err-overlap-violation (err u207))
(define-constant err-invalid-hierarchy (err u208))

;; Maximum members per team
(define-constant max-team-members u100)
(define-constant max-shadow-depth u5)

;; Data Variables
(define-data-var next-team-id uint u1)
(define-data-var next-shadow-id uint u1)
(define-data-var total-teams uint u0)
(define-data-var total-members uint u0)

;; Data Maps
;; Primary team structure
(define-map teams
  { team-id: uint }
  {
    owner: principal,
    name: (string-ascii 64),
    team-type: (string-ascii 20),
    active: bool,
    member-count: uint,
    shadow-count: uint,
    created-at: uint
  }
)

;; Team membership - primary dimension
(define-map team-members
  { team-id: uint, member: principal }
  {
    joined: bool,
    role: (string-ascii 32),
    permission-level: uint,
    is-shadow: bool
  }
)

;; Shadow teams - alternate dimension overlays
(define-map shadow-teams
  { shadow-id: uint }
  {
    parent-team-id: uint,
    name: (string-ascii 64),
    shadow-level: uint,
    overlap-factor: uint,
    active: bool,
    member-count: uint
  }
)

;; Shadow membership tracking
(define-map shadow-members
  { shadow-id: uint, member: principal }
  {
    in-primary: bool,
    in-shadow: bool,
    overlap-state: (string-ascii 32),
    visibility: uint
  }
)

;; Overlap zones - where teams "intersect" without truly meeting
(define-map overlap-zones
  { team-id-1: uint, team-id-2: uint }
  {
    overlap-type: (string-ascii 32),
    shared-members: uint,
    paradox-level: uint,
    active: bool
  }
)

;; Member registry - tracks all memberships across dimensions
(define-map member-registry
  { member: principal }
  {
    primary-teams: uint,
    shadow-teams: uint,
    total-overlaps: uint,
    hierarchy-level: uint
  }
)

;; Permission inheritance chains
(define-map permission-inheritance
  { team-id: uint, member: principal }
  {
    inherited-from: (optional uint),
    inheritance-path: (string-ascii 64),
    depth: uint
  }
)

;; Subteam relationships
(define-map subteam-relations
  { parent-id: uint, child-id: uint }
  { relation-type: (string-ascii 32), active: bool }
)

;; Public Functions

;; Create a primary team
(define-public (create-team (name (string-ascii 64)) (team-type (string-ascii 20)))
  (let
    (
      (team-id (var-get next-team-id))
      (caller tx-sender)
    )
    (asserts! (> (len name) u0) err-not-found)
    (map-set teams
      { team-id: team-id }
      {
        owner: caller,
        name: name,
        team-type: team-type,
        active: true,
        member-count: u0,
        shadow-count: u0,
        created-at: stacks-block-height
      }
    )
    ;; Add owner as first member
    (map-set team-members
      { team-id: team-id, member: caller }
      {
        joined: true,
        role: "owner",
        permission-level: u5,
        is-shadow: false
      }
    )
    (update-member-registry caller)
    (var-set next-team-id (+ team-id u1))
    (var-set total-teams (+ (var-get total-teams) u1))
    (ok team-id)
  )
)

;; Add member to primary team
(define-public (add-team-member (team-id uint) (member principal) (role (string-ascii 32)))
  (let
    (
      (team (unwrap! (map-get? teams { team-id: team-id }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get owner team)) err-owner-only)
    (asserts! (get active team) err-invalid-team)
    (asserts! (< (get member-count team) max-team-members) err-member-limit)
    
    (map-set team-members
      { team-id: team-id, member: member }
      {
        joined: true,
        role: role,
        permission-level: u3,
        is-shadow: false
      }
    )
    
    ;; Update team count
    (map-set teams
      { team-id: team-id }
      (merge team { member-count: (+ (get member-count team) u1) })
    )
    
    (update-member-registry member)
    (var-set total-members (+ (var-get total-members) u1))
    (ok true)
  )
)

;; Create shadow team (overlapping but non-intersecting)
(define-public (create-shadow-team (parent-team-id uint) (name (string-ascii 64)) (shadow-level uint))
  (let
    (
      (shadow-id (var-get next-shadow-id))
      (parent (unwrap! (map-get? teams { team-id: parent-team-id }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get owner parent)) err-owner-only)
    (asserts! (< shadow-level max-shadow-depth) err-shadow-conflict)
    
    (map-set shadow-teams
      { shadow-id: shadow-id }
      {
        parent-team-id: parent-team-id,
        name: name,
        shadow-level: shadow-level,
        overlap-factor: u0,
        active: true,
        member-count: u0
      }
    )
    
    ;; Update parent shadow count
    (map-set teams
      { team-id: parent-team-id }
      (merge parent { shadow-count: (+ (get shadow-count parent) u1) })
    )
    
    (var-set next-shadow-id (+ shadow-id u1))
    (ok shadow-id)
  )
)

;; Add member to shadow team (creates overlap paradox)
(define-public (add-shadow-member (shadow-id uint) (member principal) (overlap-state (string-ascii 32)))
  (let
    (
      (shadow (unwrap! (map-get? shadow-teams { shadow-id: shadow-id }) err-not-found))
      (parent-team (unwrap! (map-get? teams { team-id: (get parent-team-id shadow) }) err-not-found))
      (caller tx-sender)
      (in-primary (is-team-member (get parent-team-id shadow) member))
    )
    (asserts! (is-eq caller (get owner parent-team)) err-owner-only)
    (asserts! (get active shadow) err-invalid-team)
    
    ;; Create shadow membership with overlap tracking
    (map-set shadow-members
      { shadow-id: shadow-id, member: member }
      {
        in-primary: in-primary,
        in-shadow: true,
        overlap-state: overlap-state,
        visibility: (get shadow-level shadow)
      }
    )
    
    ;; Update shadow member count
    (map-set shadow-teams
      { shadow-id: shadow-id }
      (merge shadow { member-count: (+ (get member-count shadow) u1) })
    )
    
    ;; If member is in primary, increment overlap factor
    (if in-primary
      (map-set shadow-teams
        { shadow-id: shadow-id }
        (merge shadow { overlap-factor: (+ (get overlap-factor shadow) u1) })
      )
      true
    )
    
    (update-shadow-registry member)
    (ok true)
  )
)

;; Define overlap zone between teams (paradoxical intersection)
(define-public (create-overlap-zone (team-id-1 uint) (team-id-2 uint) (overlap-type (string-ascii 32)))
  (let
    (
      (team1 (unwrap! (map-get? teams { team-id: team-id-1 }) err-not-found))
      (team2 (unwrap! (map-get? teams { team-id: team-id-2 }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (or (is-eq caller (get owner team1)) (is-eq caller (get owner team2))) err-owner-only)
    (asserts! (not (is-eq team-id-1 team-id-2)) err-overlap-violation)
    
    (map-set overlap-zones
      { team-id-1: team-id-1, team-id-2: team-id-2 }
      {
        overlap-type: overlap-type,
        shared-members: u0,
        paradox-level: u1,
        active: true
      }
    )
    (ok true)
  )
)

;; Set permission inheritance
(define-public (set-permission-inheritance (team-id uint) (member principal) (inherited-from (optional uint)))
  (let
    (
      (team (unwrap! (map-get? teams { team-id: team-id }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get owner team)) err-owner-only)
    
    (map-set permission-inheritance
      { team-id: team-id, member: member }
      {
        inherited-from: inherited-from,
        inheritance-path: "direct",
        depth: u1
      }
    )
    (ok true)
  )
)

;; Create subteam relationship
(define-public (create-subteam-relation (parent-id uint) (child-id uint) (relation-type (string-ascii 32)))
  (let
    (
      (parent (unwrap! (map-get? teams { team-id: parent-id }) err-not-found))
      (child (unwrap! (map-get? teams { team-id: child-id }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get owner parent)) err-owner-only)
    (asserts! (not (is-eq parent-id child-id)) err-invalid-hierarchy)
    
    (map-set subteam-relations
      { parent-id: parent-id, child-id: child-id }
      { relation-type: relation-type, active: true }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get team details
(define-read-only (get-team (team-id uint))
  (map-get? teams { team-id: team-id })
)

;; Check if user is team member
(define-read-only (is-team-member (team-id uint) (member principal))
  (default-to false (get joined (map-get? team-members { team-id: team-id, member: member })))
)

;; Get shadow team details
(define-read-only (get-shadow-team (shadow-id uint))
  (map-get? shadow-teams { shadow-id: shadow-id })
)

;; Check shadow membership
(define-read-only (is-shadow-member (shadow-id uint) (member principal))
  (default-to false (get in-shadow (map-get? shadow-members { shadow-id: shadow-id, member: member })))
)

;; Get overlap zone
(define-read-only (get-overlap-zone (team-id-1 uint) (team-id-2 uint))
  (map-get? overlap-zones { team-id-1: team-id-1, team-id-2: team-id-2 })
)

;; Get member registry
(define-read-only (get-member-info (member principal))
  (map-get? member-registry { member: member })
)

;; Check if overlap exists (paradoxically)
(define-read-only (has-paradox-overlap (shadow-id uint) (member principal))
  (let
    (
      (shadow-mem (map-get? shadow-members { shadow-id: shadow-id, member: member }))
    )
    (match shadow-mem
      mem-data (and (get in-primary mem-data) (get in-shadow mem-data))
      false
    )
  )
)

;; Get permission inheritance
(define-read-only (get-permission-inheritance (team-id uint) (member principal))
  (map-get? permission-inheritance { team-id: team-id, member: member })
)

;; Get subteam relation
(define-read-only (get-subteam-relation (parent-id uint) (child-id uint))
  (map-get? subteam-relations { parent-id: parent-id, child-id: child-id })
)

;; Get system stats
(define-read-only (get-stats)
  {
    total-teams: (var-get total-teams),
    total-shadows: (- (var-get next-shadow-id) u1),
    total-members: (var-get total-members)
  }
)

;; Private Functions

;; Update member registry for primary teams
(define-private (update-member-registry (member principal))
  (let
    (
      (current (default-to
        { primary-teams: u0, shadow-teams: u0, total-overlaps: u0, hierarchy-level: u0 }
        (map-get? member-registry { member: member })
      ))
    )
    (map-set member-registry
      { member: member }
      {
        primary-teams: (+ (get primary-teams current) u1),
        shadow-teams: (get shadow-teams current),
        total-overlaps: (get total-overlaps current),
        hierarchy-level: (get hierarchy-level current)
      }
    )
    true
  )
)

;; Update shadow registry
(define-private (update-shadow-registry (member principal))
  (let
    (
      (current (default-to
        { primary-teams: u0, shadow-teams: u0, total-overlaps: u0, hierarchy-level: u0 }
        (map-get? member-registry { member: member })
      ))
    )
    (map-set member-registry
      { member: member }
      {
        primary-teams: (get primary-teams current),
        shadow-teams: (+ (get shadow-teams current) u1),
        total-overlaps: (+ (get total-overlaps current) u1),
        hierarchy-level: (+ (get hierarchy-level current) u1)
      }
    )
    true
  )
)

;; title: team-shadow-splitter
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

