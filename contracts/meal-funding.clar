;; MealFi Meal Funding Contract
;; Manages meal token issuance and transparent funding distribution

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_FUNDS (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_SCHOOL_NOT_FOUND (err u103))
(define-constant ERR_ALREADY_REGISTERED (err u104))
(define-constant ERR_INVALID_SCHOOL (err u105))
(define-constant ERR_FUNDING_PAUSED (err u106))
(define-constant ERR_INVALID_DONOR (err u107))

;; Data Variables
(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var total-tokens-issued uint u0)
(define-data-var total-funding-received uint u0)
(define-data-var funding-paused bool false)
(define-data-var next-school-id uint u1)

;; Data Maps

;; School registration and information
(define-map schools
    { school-id: uint }
    {
        school-address: principal,
        school-name: (string-ascii 100),
        district: (string-ascii 50),
        student-count: uint,
        meal-capacity: uint,
        is-active: bool,
        registration-date: uint,
        total-tokens-received: uint
    }
)

;; Meal token balances for schools
(define-map school-token-balances
    { school-id: uint }
    {
        available-tokens: uint,
        total-received: uint,
        total-redeemed: uint,
        last-funding-date: uint
    }
)

;; Donor contributions and tracking
(define-map donor-contributions
    { donor: principal }
    {
        total-contributed: uint,
        contribution-count: uint,
        first-contribution-date: uint,
        last-contribution-date: uint,
        preferred-schools: (list 10 uint)
    }
)

;; Funding transactions for transparency
(define-map funding-transactions
    { tx-id: uint }
    {
        donor: principal,
        amount: uint,
        target-school: (optional uint),
        tokens-issued: uint,
        transaction-date: uint,
        funding-type: (string-ascii 20)
    }
)

;; School lookup by address
(define-map school-by-address
    { school-address: principal }
    { school-id: uint }
)

;; Administrative funding allocations
(define-map admin-allocations
    { allocation-id: uint }
    {
        target-school: uint,
        amount: uint,
        allocation-date: uint,
        purpose: (string-ascii 100),
        allocated-by: principal
    }
)

;; Transaction counter
(define-data-var next-tx-id uint u1)
(define-data-var next-allocation-id uint u1)

;; Read-only functions

;; Get school information
(define-read-only (get-school (school-id uint))
    (map-get? schools { school-id: school-id })
)

;; Get school by address
(define-read-only (get-school-by-address (school-address principal))
    (match (map-get? school-by-address { school-address: school-address })
        school-lookup
            (map-get? schools { school-id: (get school-id school-lookup) })
        none
    )
)

;; Get school token balance
(define-read-only (get-school-balance (school-id uint))
    (map-get? school-token-balances { school-id: school-id })
)

;; Get donor contribution history
(define-read-only (get-donor-history (donor principal))
    (map-get? donor-contributions { donor: donor })
)

;; Get funding transaction
(define-read-only (get-funding-transaction (tx-id uint))
    (map-get? funding-transactions { tx-id: tx-id })
)

;; Get contract statistics
(define-read-only (get-funding-stats)
    {
        total-tokens-issued: (var-get total-tokens-issued),
        total-funding-received: (var-get total-funding-received),
        next-school-id: (var-get next-school-id),
        funding-paused: (var-get funding-paused),
        active-schools: (var-get next-school-id)
    }
)

;; Check if school is registered and active
(define-read-only (is-school-active (school-id uint))
    (match (map-get? schools { school-id: school-id })
        school-info
            (get is-active school-info)
        false
    )
)

;; Public functions

;; Register a new school
(define-public (register-school (school-address principal) (school-name (string-ascii 100)) (district (string-ascii 50)) (student-count uint) (meal-capacity uint))
    (let
        (
            (school-id (var-get next-school-id))
            (existing-school (map-get? school-by-address { school-address: school-address }))
        )
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (is-none existing-school) ERR_ALREADY_REGISTERED)
        (asserts! (> student-count u0) ERR_INVALID_AMOUNT)
        (asserts! (> meal-capacity u0) ERR_INVALID_AMOUNT)
        
        ;; Create school record
        (map-set schools
            { school-id: school-id }
            {
                school-address: school-address,
                school-name: school-name,
                district: district,
                student-count: student-count,
                meal-capacity: meal-capacity,
                is-active: true,
                registration-date: stacks-block-height,
                total-tokens-received: u0
            }
        )
        
        ;; Initialize school token balance
        (map-set school-token-balances
            { school-id: school-id }
            {
                available-tokens: u0,
                total-received: u0,
                total-redeemed: u0,
                last-funding-date: u0
            }
        )
        
        ;; Create address lookup
        (map-set school-by-address
            { school-address: school-address }
            { school-id: school-id }
        )
        
        (var-set next-school-id (+ school-id u1))
        (ok school-id)
    )
)

;; Make a donation to fund school meals
(define-public (donate-for-meals (amount uint) (target-school (optional uint)))
    (let
        (
            (tx-id (var-get next-tx-id))
            (tokens-to-issue amount) ;; 1:1 ratio for simplicity
            (donor-history (default-to
                { total-contributed: u0, contribution-count: u0, first-contribution-date: u0, last-contribution-date: u0, preferred-schools: (list) }
                (map-get? donor-contributions { donor: tx-sender })
            ))
        )
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (not (var-get funding-paused)) ERR_FUNDING_PAUSED)
        
        ;; Validate target school if specified
        (match target-school
            school-id
                (asserts! (is-school-active school-id) ERR_INVALID_SCHOOL)
            true
        )
        
        ;; Record funding transaction
        (map-set funding-transactions
            { tx-id: tx-id }
            {
                donor: tx-sender,
                amount: amount,
                target-school: target-school,
                tokens-issued: tokens-to-issue,
                transaction-date: stacks-block-height,
                funding-type: "donation"
            }
        )
        
        ;; Update donor history
        (map-set donor-contributions
            { donor: tx-sender }
            {
                total-contributed: (+ (get total-contributed donor-history) amount),
                contribution-count: (+ (get contribution-count donor-history) u1),
                first-contribution-date: (if (is-eq (get first-contribution-date donor-history) u0)
                    stacks-block-height
                    (get first-contribution-date donor-history)
                ),
                last-contribution-date: stacks-block-height,
                preferred-schools: (get preferred-schools donor-history)
            }
        )
        
        ;; Distribute tokens to target school or system-wide
        (unwrap! 
            (match target-school
                school-id
                    (distribute-tokens-to-school school-id tokens-to-issue)
                (distribute-tokens-system-wide tokens-to-issue)
            )
            ERR_INVALID_SCHOOL
        )
        
        ;; Update global statistics
        (var-set total-tokens-issued (+ (var-get total-tokens-issued) tokens-to-issue))
        (var-set total-funding-received (+ (var-get total-funding-received) amount))
        (var-set next-tx-id (+ tx-id u1))
        
        (ok tx-id)
    )
)

;; Administrative funding allocation
(define-public (allocate-admin-funding (school-id uint) (amount uint) (purpose (string-ascii 100)))
    (let
        (
            (allocation-id (var-get next-allocation-id))
            (tokens-to-issue amount)
            (tx-id (var-get next-tx-id))
        )
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (is-school-active school-id) ERR_INVALID_SCHOOL)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (not (var-get funding-paused)) ERR_FUNDING_PAUSED)
        
        ;; Record administrative allocation
        (map-set admin-allocations
            { allocation-id: allocation-id }
            {
                target-school: school-id,
                amount: amount,
                allocation-date: stacks-block-height,
                purpose: purpose,
                allocated-by: tx-sender
            }
        )
        
        ;; Record as funding transaction
        (map-set funding-transactions
            { tx-id: tx-id }
            {
                donor: tx-sender,
                amount: amount,
                target-school: (some school-id),
                tokens-issued: tokens-to-issue,
                transaction-date: stacks-block-height,
                funding-type: "admin-allocation"
            }
        )
        
        ;; Distribute tokens to school
        (unwrap! (distribute-tokens-to-school school-id tokens-to-issue) ERR_INVALID_SCHOOL)
        
        ;; Update global statistics
        (var-set total-tokens-issued (+ (var-get total-tokens-issued) tokens-to-issue))
        (var-set total-funding-received (+ (var-get total-funding-received) amount))
        (var-set next-tx-id (+ tx-id u1))
        (var-set next-allocation-id (+ allocation-id u1))
        
        (ok allocation-id)
    )
)

;; Redeem tokens for meal distribution (called by meal-distribution contract)
(define-public (redeem-meal-tokens (school-id uint) (token-amount uint))
    (let
        (
            (school-info (unwrap! (map-get? schools { school-id: school-id }) ERR_SCHOOL_NOT_FOUND))
            (school-balance (unwrap! (map-get? school-token-balances { school-id: school-id }) ERR_SCHOOL_NOT_FOUND))
            (new-available (- (get available-tokens school-balance) token-amount))
        )
        (asserts! (is-eq tx-sender (get school-address school-info)) ERR_UNAUTHORIZED)
        (asserts! (get is-active school-info) ERR_INVALID_SCHOOL)
        (asserts! (>= (get available-tokens school-balance) token-amount) ERR_INSUFFICIENT_FUNDS)
        
        ;; Update school token balance
        (map-set school-token-balances
            { school-id: school-id }
            (merge school-balance
                {
                    available-tokens: new-available,
                    total-redeemed: (+ (get total-redeemed school-balance) token-amount)
                }
            )
        )
        
        (ok token-amount)
    )
)

;; Toggle funding pause (emergency function)
(define-public (toggle-funding-pause)
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (var-set funding-paused (not (var-get funding-paused)))
        (ok (var-get funding-paused))
    )
)

;; Update school information
(define-public (update-school-info (school-id uint) (student-count uint) (meal-capacity uint))
    (let
        (
            (school-info (unwrap! (map-get? schools { school-id: school-id }) ERR_SCHOOL_NOT_FOUND))
        )
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (> student-count u0) ERR_INVALID_AMOUNT)
        (asserts! (> meal-capacity u0) ERR_INVALID_AMOUNT)
        
        (map-set schools
            { school-id: school-id }
            (merge school-info
                {
                    student-count: student-count,
                    meal-capacity: meal-capacity
                }
            )
        )
        (ok true)
    )
)

;; Private functions

;; Distribute tokens to a specific school
(define-private (distribute-tokens-to-school (school-id uint) (token-amount uint))
    (let
        (
            (school-info (unwrap! (map-get? schools { school-id: school-id }) ERR_SCHOOL_NOT_FOUND))
            (school-balance (unwrap! (map-get? school-token-balances { school-id: school-id }) ERR_SCHOOL_NOT_FOUND))
        )
        (asserts! (get is-active school-info) ERR_INVALID_SCHOOL)
        
        ;; Update school token balance
        (map-set school-token-balances
            { school-id: school-id }
            (merge school-balance
                {
                    available-tokens: (+ (get available-tokens school-balance) token-amount),
                    total-received: (+ (get total-received school-balance) token-amount),
                    last-funding-date: stacks-block-height
                }
            )
        )
        
        ;; Update school total tokens received
        (map-set schools
            { school-id: school-id }
            (merge school-info
                {
                    total-tokens-received: (+ (get total-tokens-received school-info) token-amount)
                }
            )
        )
        
        (ok token-amount)
    )
)

;; Distribute tokens system-wide based on need (simplified distribution)
(define-private (distribute-tokens-system-wide (token-amount uint))
    ;; For simplicity, we'll distribute to school ID 1 if it exists
    ;; In a real implementation, this would use a more sophisticated algorithm
    (if (is-school-active u1)
        (distribute-tokens-to-school u1 token-amount)
        (ok token-amount)
    )
)

