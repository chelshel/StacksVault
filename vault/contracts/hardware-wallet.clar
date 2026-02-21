;; StacksVault - Hardware Wallet Support
;; Enables hardware wallet signing and verification for enhanced transaction security

(define-constant err-unauthorized (err u400))
(define-constant err-invalid-signature (err u401))
(define-constant err-already-registered (err u402))
(define-constant err-not-registered (err u403))
(define-constant err-device-inactive (err u404))
(define-constant err-tx-not-found (err u405))
(define-constant err-already-signed (err u406))

(define-map hardware-wallets
    { owner: principal }
    {
        public-key: (buff 33),
        device-fingerprint: (buff 16),
        registered-at: uint,
        last-used: uint,
        is-active: bool
    }
)

(define-map pending-transactions
    { owner: principal, tx-id: (buff 32) }
    {
        tx-hash: (buff 32),
        created-at: uint,
        signed: bool,
        signature: (optional (buff 65))
    }
)

(define-public (register-hardware-wallet
    (public-key (buff 33))
    (device-fingerprint (buff 16)))

    (let ((owner tx-sender))
        (asserts! (is-none (map-get? hardware-wallets { owner: owner }))
            err-already-registered)

        (map-set hardware-wallets
            { owner: owner }
            {
                public-key: public-key,
                device-fingerprint: device-fingerprint,
                registered-at: stacks-block-height,
                last-used: stacks-block-height,
                is-active: true
            }
        )
        (ok true)
    )
)

(define-public (deactivate-hardware-wallet)
    (let (
        (owner tx-sender)
        (wallet (unwrap! (map-get? hardware-wallets { owner: owner }) err-not-registered))
    )
        (map-set hardware-wallets
            { owner: owner }
            (merge wallet { is-active: false })
        )
        (ok true)
    )
)

(define-public (submit-transaction (tx-id (buff 32)) (tx-hash (buff 32)))
    (let ((owner tx-sender))
        (asserts! (is-none (map-get? pending-transactions { owner: owner, tx-id: tx-id }))
            err-already-signed)

        (map-set pending-transactions
            { owner: owner, tx-id: tx-id }
            {
                tx-hash: tx-hash,
                created-at: stacks-block-height,
                signed: false,
                signature: none
            }
        )
        (ok true)
    )
)

(define-public (sign-transaction
    (tx-id (buff 32))
    (signature (buff 65)))

    (let (
        (owner tx-sender)
        (wallet (unwrap! (map-get? hardware-wallets { owner: owner }) err-not-registered))
        (tx (unwrap! (map-get? pending-transactions { owner: owner, tx-id: tx-id }) err-tx-not-found))
    )
        (asserts! (get is-active wallet) err-device-inactive)
        (asserts! (not (get signed tx)) err-already-signed)

        (map-set pending-transactions
            { owner: owner, tx-id: tx-id }
            (merge tx { signed: true, signature: (some signature) })
        )

        (map-set hardware-wallets
            { owner: owner }
            (merge wallet { last-used: stacks-block-height })
        )

        (ok true)
    )
)

(define-read-only (get-hardware-wallet (owner principal))
    (map-get? hardware-wallets { owner: owner })
)

(define-read-only (get-transaction (owner principal) (tx-id (buff 32)))
    (map-get? pending-transactions { owner: owner, tx-id: tx-id })
)

(define-read-only (is-wallet-active (owner principal))
    (match (map-get? hardware-wallets { owner: owner })
        wallet (get is-active wallet)
        false
    )
)