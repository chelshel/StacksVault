;; StacksVault - Biometric Authentication Layer
;; Secure mobile wallet authentication using biometric verification

(define-constant err-unauthorized (err u400))
(define-constant err-invalid-credentials (err u401))
(define-constant err-session-expired (err u402))
(define-constant err-already-registered (err u403))
(define-constant err-not-registered (err u404))

(define-constant session-duration u144) ;; ~24 hours in blocks

(define-map biometric-credentials
    { wallet-address: principal }
    {
        credential-hash: (buff 32),
        registered-at: uint,
        device-id: (buff 16),
        last-auth: uint,
        auth-count: uint
    }
)

(define-map active-sessions
    { wallet-address: principal, session-id: (buff 16) }
    {
        created-at: uint,
        expires-at: uint,
        device-id: (buff 16),
        is-active: bool
    }
)

(define-map auth-attempts
    { wallet-address: principal }
    {
        recent-failures: uint,
        last-attempt: uint,
        locked-until: uint
    }
)

(define-public (register-biometric
    (credential-hash (buff 32))
    (device-id (buff 16)))

    (let ((wallet tx-sender))
        (asserts! (is-none (map-get? biometric-credentials { wallet-address: wallet }))
            err-already-registered)

        (map-set biometric-credentials
            { wallet-address: wallet }
            {
                credential-hash: credential-hash,
                registered-at: stacks-block-height,
                device-id: device-id,
                last-auth: stacks-block-height,
                auth-count: u0
            }
        )
        (ok true)
    )
)

(define-public (authenticate
    (credential-hash (buff 32))
    (device-id (buff 16))
    (session-id (buff 16)))

    (let (
        (wallet tx-sender)
        (stored-creds (unwrap! (map-get? biometric-credentials { wallet-address: wallet })
            err-not-registered))
        (current-block stacks-block-height)
    )
        (asserts! (is-eq credential-hash (get credential-hash stored-creds))
            err-invalid-credentials)
        (asserts! (is-eq device-id (get device-id stored-creds))
            err-unauthorized)

        (map-set active-sessions
            { wallet-address: wallet, session-id: session-id }
            {
                created-at: current-block,
                expires-at: (+ current-block session-duration),
                device-id: device-id,
                is-active: true
            }
        )

        (map-set biometric-credentials
            { wallet-address: wallet }
            (merge stored-creds {
                last-auth: current-block,
                auth-count: (+ (get auth-count stored-creds) u1)
            })
        )

        (ok { session-id: session-id, expires-at: (+ current-block session-duration) })
    )
)

(define-public (validate-session (session-id (buff 16)))
    (let (
        (wallet tx-sender)
        (session (unwrap! (map-get? active-sessions { wallet-address: wallet, session-id: session-id })
            err-unauthorized))
    )
        (asserts! (get is-active session) err-unauthorized)
        (asserts! (< stacks-block-height (get expires-at session)) err-session-expired)

        (ok true)
    )
)

(define-public (revoke-session (session-id (buff 16)))
    (let ((wallet tx-sender))
        (match (map-get? active-sessions { wallet-address: wallet, session-id: session-id })
            session (begin
                (map-set active-sessions
                    { wallet-address: wallet, session-id: session-id }
                    (merge session { is-active: false }))
                (ok true))
            err-unauthorized
        )
    )
)

(define-read-only (get-session-info (wallet principal) (session-id (buff 16)))
    (map-get? active-sessions { wallet-address: wallet, session-id: session-id })
)

(define-read-only (is-registered (wallet principal))
    (is-some (map-get? biometric-credentials { wallet-address: wallet }))
)

(define-read-only (get-auth-stats (wallet principal))
    (map-get? biometric-credentials { wallet-address: wallet })
)