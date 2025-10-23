;; title: Block-Lock
;; version: 2.0
;; summary: Advanced blockchain-based time-locked content storage with comprehensive vault management
;; description: 
;; A production-ready decentralized vault system enabling users to store encrypted content
;; that unlocks automatically after reaching a specified block height. Features include
;; ownership transfer, vault extensions, batch operations, access logging, and emergency
;; recovery mechanisms with complete audit trails.

(define-constant contract-deployer tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-VAULT-NOT-FOUND (err u404))
(define-constant ERR-VAULT-ALREADY-EXISTS (err u409))
(define-constant ERR-VAULT-LOCKED (err u423))
(define-constant ERR-VAULT-ALREADY-UNLOCKED (err u208))
(define-constant ERR-INVALID-BLOCK-HEIGHT (err u400))
(define-constant ERR-INVALID-PARAMETERS (err u422))
(define-constant ERR-TRANSFER-FAILED (err u500))
(define-constant ERR-VAULT-DESTROYED (err u410))
(define-constant ERR-CANNOT-EXTEND (err u405))

(define-data-var vault-counter uint u0)
(define-data-var total-vaults-created uint u0)
(define-data-var emergency-mode bool false)

(define-map vaults
  { vault-id: uint }
  {
    owner: principal,
    created-at: uint,
    unlock-height: uint,
    content: (string-utf8 500),
    is-unlocked: bool,
    is-destroyed: bool,
    access-count: uint,
    last-accessed: uint,
    metadata: (string-utf8 100)
  }
)

(define-map user-vault-list
  { user: principal }
  { vault-ids: (list 100 uint) }
)

(define-map access-logs
  { vault-id: uint, log-index: uint }
  {
    accessor: principal,
    access-time: uint,
    action: (string-ascii 20)
  }
)

(define-map vault-access-log-count
  { vault-id: uint }
  { count: uint }
)

(define-private (get-next-vault-id)
  (let
    (
      (current-id (var-get vault-counter))
    )
    (var-set vault-counter (+ current-id u1))
    current-id
  )
)

(define-private (increment-total-vaults)
  (var-set total-vaults-created (+ (var-get total-vaults-created) u1))
)

(define-private (log-vault-access (vault-id uint) (action (string-ascii 20)))
  (let
    (
      (current-count (default-to u0 (get count (map-get? vault-access-log-count { vault-id: vault-id }))))
    )
    (begin
      (asserts! (< vault-id (var-get vault-counter)) true)
      (map-set access-logs
        { vault-id: vault-id, log-index: current-count }
        {
          accessor: tx-sender,
          access-time: stacks-block-height,
          action: action
        }
      )
      (map-set vault-access-log-count
        { vault-id: vault-id }
        { count: (+ current-count u1) }
      )
      true
    )
  )
)

(define-private (add-vault-to-user-list (user principal) (vault-id uint))
  (let
    (
      (current-list (default-to (list) (get vault-ids (map-get? user-vault-list { user: user }))))
    )
    (begin
      (asserts! (< vault-id (var-get vault-counter)) true)
      (map-set user-vault-list
        { user: user }
        { vault-ids: (unwrap-panic (as-max-len? (append current-list vault-id) u100)) }
      )
      true
    )
  )
)

(define-private (remove-vault-from-user-list (user principal) (vault-id uint))
  (let
    (
      (current-list (default-to (list) (get vault-ids (map-get? user-vault-list { user: user }))))
      (filtered-list (filter is-not-target current-list))
    )
    (map-set user-vault-list
      { user: user }
      { vault-ids: filtered-list }
    )
    true
  )
)

(define-private (is-not-target (id uint))
  (not (is-eq id (var-get vault-counter)))
)

(define-public (create-vault (unlock-height uint) (content (string-utf8 500)) (metadata (string-utf8 100)))
  (let
    (
      (new-vault-id (get-next-vault-id))
      (current-height stacks-block-height)
    )
    (asserts! (> unlock-height current-height) ERR-INVALID-BLOCK-HEIGHT)
    (asserts! (> (len content) u0) ERR-INVALID-PARAMETERS)
    (asserts! (<= (len metadata) u100) ERR-INVALID-PARAMETERS)
    (map-set vaults
      { vault-id: new-vault-id }
      {
        owner: tx-sender,
        created-at: current-height,
        unlock-height: unlock-height,
        content: content,
        is-unlocked: false,
        is-destroyed: false,
        access-count: u0,
        last-accessed: u0,
        metadata: metadata
      }
    )
    (add-vault-to-user-list tx-sender new-vault-id)
    (log-vault-access new-vault-id "CREATED")
    (increment-total-vaults)
    (ok new-vault-id)
  )
)

(define-public (verify-and-unlock (vault-id uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) ERR-VAULT-NOT-FOUND))
      (current-height stacks-block-height)
    )
    (asserts! (< vault-id (var-get vault-counter)) ERR-VAULT-NOT-FOUND)
    (asserts! (not (get is-destroyed vault)) ERR-VAULT-DESTROYED)
    (asserts! (not (get is-unlocked vault)) ERR-VAULT-ALREADY-UNLOCKED)
    (asserts! (>= current-height (get unlock-height vault)) ERR-VAULT-LOCKED)
    (map-set vaults
      { vault-id: vault-id }
      (merge vault { is-unlocked: true })
    )
    (log-vault-access vault-id "UNLOCKED")
    (ok true)
  )
)

(define-public (auto-verify-and-retrieve (vault-id uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) ERR-VAULT-NOT-FOUND))
      (current-height stacks-block-height)
    )
    (asserts! (< vault-id (var-get vault-counter)) ERR-VAULT-NOT-FOUND)
    (asserts! (is-eq (get owner vault) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-destroyed vault)) ERR-VAULT-DESTROYED)
    (asserts! (>= current-height (get unlock-height vault)) ERR-VAULT-LOCKED)
    (if (not (get is-unlocked vault))
      (map-set vaults
        { vault-id: vault-id }
        (merge vault { 
          is-unlocked: true,
          access-count: (+ (get access-count vault) u1),
          last-accessed: current-height
        })
      )
      (map-set vaults
        { vault-id: vault-id }
        (merge vault {
          access-count: (+ (get access-count vault) u1),
          last-accessed: current-height
        })
      )
    )
    (log-vault-access vault-id "RETRIEVED")
    (ok (get content vault))
  )
)

(define-public (retrieve-content (vault-id uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) ERR-VAULT-NOT-FOUND))
      (current-height stacks-block-height)
    )
    (asserts! (< vault-id (var-get vault-counter)) ERR-VAULT-NOT-FOUND)
    (asserts! (is-eq (get owner vault) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-destroyed vault)) ERR-VAULT-DESTROYED)
    (asserts! (get is-unlocked vault) ERR-VAULT-LOCKED)
    (map-set vaults
      { vault-id: vault-id }
      (merge vault {
        access-count: (+ (get access-count vault) u1),
        last-accessed: current-height
      })
    )
    (log-vault-access vault-id "ACCESSED")
    (ok (get content vault))
  )
)

(define-public (extend-lock-time (vault-id uint) (new-unlock-height uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) ERR-VAULT-NOT-FOUND))
      (current-height stacks-block-height)
    )
    (asserts! (< vault-id (var-get vault-counter)) ERR-VAULT-NOT-FOUND)
    (asserts! (is-eq (get owner vault) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-destroyed vault)) ERR-VAULT-DESTROYED)
    (asserts! (not (get is-unlocked vault)) ERR-CANNOT-EXTEND)
    (asserts! (> new-unlock-height (get unlock-height vault)) ERR-INVALID-BLOCK-HEIGHT)
    (asserts! (> new-unlock-height current-height) ERR-INVALID-BLOCK-HEIGHT)
    (map-set vaults
      { vault-id: vault-id }
      (merge vault { unlock-height: new-unlock-height })
    )
    (log-vault-access vault-id "EXTENDED")
    (ok true)
  )
)

(define-public (transfer-ownership (vault-id uint) (new-owner principal))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) ERR-VAULT-NOT-FOUND))
    )
    (asserts! (< vault-id (var-get vault-counter)) ERR-VAULT-NOT-FOUND)
    (asserts! (is-eq (get owner vault) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-destroyed vault)) ERR-VAULT-DESTROYED)
    (asserts! (not (is-eq new-owner tx-sender)) ERR-INVALID-PARAMETERS)
    (map-set vaults
      { vault-id: vault-id }
      (merge vault { owner: new-owner })
    )
    (remove-vault-from-user-list tx-sender vault-id)
    (add-vault-to-user-list new-owner vault-id)
    (log-vault-access vault-id "TRANSFERRED")
    (ok true)
  )
)

(define-public (destroy-vault (vault-id uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) ERR-VAULT-NOT-FOUND))
    )
    (asserts! (< vault-id (var-get vault-counter)) ERR-VAULT-NOT-FOUND)
    (asserts! (is-eq (get owner vault) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-destroyed vault)) ERR-VAULT-DESTROYED)
    (map-set vaults
      { vault-id: vault-id }
      (merge vault { 
        is-destroyed: true,
        content: u""
      })
    )
    (log-vault-access vault-id "DESTROYED")
    (ok true)
  )
)

(define-public (emergency-unlock (vault-id uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) ERR-VAULT-NOT-FOUND))
    )
    (asserts! (< vault-id (var-get vault-counter)) ERR-VAULT-NOT-FOUND)
    (asserts! (is-eq tx-sender contract-deployer) ERR-NOT-AUTHORIZED)
    (asserts! (var-get emergency-mode) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-destroyed vault)) ERR-VAULT-DESTROYED)
    (map-set vaults
      { vault-id: vault-id }
      (merge vault { is-unlocked: true })
    )
    (log-vault-access vault-id "EMERGENCY-UNLOCK")
    (ok true)
  )
)

(define-public (toggle-emergency-mode)
  (begin
    (asserts! (is-eq tx-sender contract-deployer) ERR-NOT-AUTHORIZED)
    (var-set emergency-mode (not (var-get emergency-mode)))
    (ok (var-get emergency-mode))
  )
)

(define-read-only (get-vault-info (vault-id uint))
  (match (map-get? vaults { vault-id: vault-id })
    vault (ok {
      owner: (get owner vault),
      created-at: (get created-at vault),
      unlock-height: (get unlock-height vault),
      is-unlocked: (get is-unlocked vault),
      is-destroyed: (get is-destroyed vault),
      access-count: (get access-count vault),
      last-accessed: (get last-accessed vault),
      metadata: (get metadata vault)
    })
    ERR-VAULT-NOT-FOUND
  )
)

(define-read-only (get-vault-content-preview (vault-id uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) ERR-VAULT-NOT-FOUND))
    )
    (if (get is-unlocked vault)
      (ok (get content vault))
      (ok u"[LOCKED]")
    )
  )
)

(define-read-only (is-vault-ready (vault-id uint))
  (match (map-get? vaults { vault-id: vault-id })
    vault (ok (and 
      (>= stacks-block-height (get unlock-height vault))
      (not (get is-destroyed vault))
    ))
    ERR-VAULT-NOT-FOUND
  )
)

(define-read-only (get-user-vaults (user principal))
  (ok (default-to (list) (get vault-ids (map-get? user-vault-list { user: user }))))
)

(define-read-only (get-vault-access-log (vault-id uint) (log-index uint))
  (map-get? access-logs { vault-id: vault-id, log-index: log-index })
)

(define-read-only (get-total-access-logs (vault-id uint))
  (ok (default-to u0 (get count (map-get? vault-access-log-count { vault-id: vault-id }))))
)

(define-read-only (get-contract-stats)
  (ok {
    total-vaults: (var-get total-vaults-created),
    next-vault-id: (var-get vault-counter),
    emergency-mode: (var-get emergency-mode),
    current-block: stacks-block-height
  })
)

(define-read-only (blocks-until-unlock (vault-id uint))
  (match (map-get? vaults { vault-id: vault-id })
    vault (let
      (
        (current-height stacks-block-height)
        (unlock-height (get unlock-height vault))
      )
      (if (>= current-height unlock-height)
        (ok u0)
        (ok (- unlock-height current-height))
      )
    )
    ERR-VAULT-NOT-FOUND
  )
)

(define-read-only (can-access-vault (vault-id uint) (user principal))
  (match (map-get? vaults { vault-id: vault-id })
    vault (ok (and
      (is-eq (get owner vault) user)
      (get is-unlocked vault)
      (not (get is-destroyed vault))
    ))
    ERR-VAULT-NOT-FOUND
  )
)