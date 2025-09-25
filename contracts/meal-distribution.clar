;; MealFi Meal Distribution Contract
;; Manages meal redemption and student meal tracking

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_MEAL_NOT_AVAILABLE (err u201))
(define-constant ERR_INSUFFICIENT_TOKENS (err u202))
(define-constant ERR_STUDENT_NOT_FOUND (err u203))
(define-constant ERR_INVALID_MEAL_TYPE (err u204))
(define-constant ERR_SCHOOL_NOT_REGISTERED (err u205))
(define-constant ERR_DAILY_LIMIT_EXCEEDED (err u206))
(define-constant ERR_INVALID_NUTRITIONAL_DATA (err u207))
(define-constant ERR_MEAL_PROGRAM_INACTIVE (err u208))

;; Data Variables
(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var total-meals-distributed uint u0)
(define-data-var next-meal-id uint u1)
(define-data-var next-student-id uint u1)
(define-data-var distribution-active bool true)

;; Data Maps

;; Meal programs registered by schools
(define-map meal-programs
    { school-address: principal }
    {
        school-name: (string-ascii 100),
        program-active: bool,
        daily-meal-limit: uint,
        meal-types-offered: (list 10 (string-ascii 50)),
        registration-date: uint,
        total-meals-served: uint,
        average-meal-rating: uint
    }
)

;; Available meal types and their nutritional information
(define-map meal-types
    { meal-type: (string-ascii 50) }
    {
        calories: uint,
        protein-grams: uint,
        carbs-grams: uint,
        fat-grams: uint,
        fiber-grams: uint,
        sodium-mg: uint,
        cost-per-meal: uint,
        is-available: bool
    }
)

;; Student meal tracking (anonymous but trackable)
(define-map student-meal-records
    { student-id: uint }
    {
        school-address: principal,
        meals-received-today: uint,
        total-meals-received: uint,
        last-meal-date: uint,
        dietary-restrictions: (list 5 (string-ascii 30)),
        preferred-meal-types: (list 3 (string-ascii 50))
    }
)

;; Daily meal distribution tracking
(define-map daily-distributions
    { school-address: principal, date: uint }
    {
        total-meals-served: uint,
        meals-by-type: (list 10 { meal-type: (string-ascii 50), count: uint }),
        tokens-redeemed: uint,
        average-rating: uint
    }
)

;; Individual meal distribution records
(define-map meal-distributions
    { meal-id: uint }
    {
        school-address: principal,
        student-id: uint,
        meal-type: (string-ascii 50),
        distribution-date: uint,
        tokens-used: uint,
        meal-rating: (optional uint),
        special-notes: (string-ascii 200)
    }
)

;; Meal feedback and quality tracking
(define-map meal-feedback
    { meal-id: uint }
    {
        rating: uint,
        feedback-text: (string-ascii 300),
        nutritional-satisfaction: uint,
        taste-rating: uint,
        portion-size-rating: uint,
        feedback-date: uint
    }
)

;; Nutritional goals and tracking
(define-map school-nutrition-goals
    { school-address: principal }
    {
        daily-calorie-target: uint,
        daily-protein-target: uint,
        daily-fiber-target: uint,
        sodium-limit: uint,
        goal-achievement-rate: uint
    }
)

;; Read-only functions

;; Get meal program information
(define-read-only (get-meal-program (school-address principal))
    (map-get? meal-programs { school-address: school-address })
)

;; Get meal type nutritional information
(define-read-only (get-meal-type-info (meal-type (string-ascii 50)))
    (map-get? meal-types { meal-type: meal-type })
)

;; Get student meal record (privacy-preserving)
(define-read-only (get-student-meal-record (student-id uint))
    (map-get? student-meal-records { student-id: student-id })
)

;; Get daily distribution stats
(define-read-only (get-daily-distribution (school-address principal) (date uint))
    (map-get? daily-distributions { school-address: school-address, date: date })
)

;; Get meal distribution record
(define-read-only (get-meal-distribution (meal-id uint))
    (map-get? meal-distributions { meal-id: meal-id })
)

;; Get contract statistics
(define-read-only (get-distribution-stats)
    {
        total-meals-distributed: (var-get total-meals-distributed),
        next-meal-id: (var-get next-meal-id),
        next-student-id: (var-get next-student-id),
        distribution-active: (var-get distribution-active)
    }
)

;; Check if student can receive meal today
(define-read-only (can-student-receive-meal (student-id uint))
    (match (map-get? student-meal-records { student-id: student-id })
        student-record
            (let
                (
                    (program-info (unwrap! (map-get? meal-programs { school-address: (get school-address student-record) }) false))
                )
                (and
                    (get program-active program-info)
                    (< (get meals-received-today student-record) (get daily-meal-limit program-info))
                    (var-get distribution-active)
                )
            )
        false
    )
)

;; Public functions

;; Register meal program for a school
(define-public (register-meal-program (school-name (string-ascii 100)) (daily-limit uint) (offered-meals (list 10 (string-ascii 50))))
    (let
        (
            (existing-program (map-get? meal-programs { school-address: tx-sender }))
        )
        (asserts! (is-none existing-program) ERR_SCHOOL_NOT_REGISTERED)
        (asserts! (> daily-limit u0) ERR_INVALID_MEAL_TYPE)
        
        (map-set meal-programs
            { school-address: tx-sender }
            {
                school-name: school-name,
                program-active: true,
                daily-meal-limit: daily-limit,
                meal-types-offered: offered-meals,
                registration-date: stacks-block-height,
                total-meals-served: u0,
                average-meal-rating: u0
            }
        )
        
        (ok true)
    )
)

;; Add meal type with nutritional information
(define-public (add-meal-type (meal-type (string-ascii 50)) (calories uint) (protein uint) (carbs uint) (fat uint) (fiber uint) (sodium uint) (cost uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (> calories u0) ERR_INVALID_NUTRITIONAL_DATA)
        
        (map-set meal-types
            { meal-type: meal-type }
            {
                calories: calories,
                protein-grams: protein,
                carbs-grams: carbs,
                fat-grams: fat,
                fiber-grams: fiber,
                sodium-mg: sodium,
                cost-per-meal: cost,
                is-available: true
            }
        )
        
        (ok true)
    )
)

;; Register student for meal program (privacy-preserving)
(define-public (register-student (school-address principal) (dietary-restrictions (list 5 (string-ascii 30))))
    (let
        (
            (student-id (var-get next-student-id))
            (program-info (unwrap! (map-get? meal-programs { school-address: school-address }) ERR_SCHOOL_NOT_REGISTERED))
        )
        (asserts! (get program-active program-info) ERR_MEAL_PROGRAM_INACTIVE)
        
        (map-set student-meal-records
            { student-id: student-id }
            {
                school-address: school-address,
                meals-received-today: u0,
                total-meals-received: u0,
                last-meal-date: u0,
                dietary-restrictions: dietary-restrictions,
                preferred-meal-types: (list)
            }
        )
        
        (var-set next-student-id (+ student-id u1))
        (ok student-id)
    )
)

;; Distribute meal to student
(define-public (distribute-meal (student-id uint) (meal-type (string-ascii 50)) (special-notes (string-ascii 200)))
    (let
        (
            (meal-id (var-get next-meal-id))
            (student-record (unwrap! (map-get? student-meal-records { student-id: student-id }) ERR_STUDENT_NOT_FOUND))
            (program-info (unwrap! (map-get? meal-programs { school-address: (get school-address student-record) }) ERR_SCHOOL_NOT_REGISTERED))
            (meal-info (unwrap! (map-get? meal-types { meal-type: meal-type }) ERR_INVALID_MEAL_TYPE))
            (tokens-needed (get cost-per-meal meal-info))
        )
        (asserts! (is-eq tx-sender (get school-address student-record)) ERR_UNAUTHORIZED)
        (asserts! (get program-active program-info) ERR_MEAL_PROGRAM_INACTIVE)
        (asserts! (get is-available meal-info) ERR_MEAL_NOT_AVAILABLE)
        (asserts! (can-student-receive-meal student-id) ERR_DAILY_LIMIT_EXCEEDED)
        (asserts! (var-get distribution-active) ERR_MEAL_PROGRAM_INACTIVE)
        
        ;; Record meal distribution
        (map-set meal-distributions
            { meal-id: meal-id }
            {
                school-address: (get school-address student-record),
                student-id: student-id,
                meal-type: meal-type,
                distribution-date: stacks-block-height,
                tokens-used: tokens-needed,
                meal-rating: none,
                special-notes: special-notes
            }
        )
        
        ;; Update student record
        (map-set student-meal-records
            { student-id: student-id }
            (merge student-record
                {
                    meals-received-today: (+ (get meals-received-today student-record) u1),
                    total-meals-received: (+ (get total-meals-received student-record) u1),
                    last-meal-date: stacks-block-height
                }
            )
        )
        
        ;; Update program statistics
        (map-set meal-programs
            { school-address: (get school-address student-record) }
            (merge program-info
                {
                    total-meals-served: (+ (get total-meals-served program-info) u1)
                }
            )
        )
        
        ;; Update daily distribution tracking
        (let
            (
                (today-date (/ stacks-block-height u144)) ;; Approximate daily blocks
                (daily-dist (default-to
                    { total-meals-served: u0, meals-by-type: (list), tokens-redeemed: u0, average-rating: u0 }
                    (map-get? daily-distributions { school-address: (get school-address student-record), date: today-date })
                ))
            )
            (map-set daily-distributions
                { school-address: (get school-address student-record), date: today-date }
                (merge daily-dist
                    {
                        total-meals-served: (+ (get total-meals-served daily-dist) u1),
                        tokens-redeemed: (+ (get tokens-redeemed daily-dist) tokens-needed)
                    }
                )
            )
        )
        
        ;; Update global statistics
        (var-set total-meals-distributed (+ (var-get total-meals-distributed) u1))
        (var-set next-meal-id (+ meal-id u1))
        
        (ok meal-id)
    )
)

;; Submit meal feedback
(define-public (submit-meal-feedback (meal-id uint) (rating uint) (feedback-text (string-ascii 300)) (nutritional-satisfaction uint) (taste-rating uint) (portion-size-rating uint))
    (let
        (
            (meal-dist (unwrap! (map-get? meal-distributions { meal-id: meal-id }) ERR_MEAL_NOT_AVAILABLE))
        )
        (asserts! (and (<= rating u5) (>= rating u1)) ERR_INVALID_MEAL_TYPE)
        (asserts! (and (<= nutritional-satisfaction u5) (>= nutritional-satisfaction u1)) ERR_INVALID_MEAL_TYPE)
        (asserts! (and (<= taste-rating u5) (>= taste-rating u1)) ERR_INVALID_MEAL_TYPE)
        (asserts! (and (<= portion-size-rating u5) (>= portion-size-rating u1)) ERR_INVALID_MEAL_TYPE)
        
        ;; Record feedback
        (map-set meal-feedback
            { meal-id: meal-id }
            {
                rating: rating,
                feedback-text: feedback-text,
                nutritional-satisfaction: nutritional-satisfaction,
                taste-rating: taste-rating,
                portion-size-rating: portion-size-rating,
                feedback-date: stacks-block-height
            }
        )
        
        ;; Update meal distribution with rating
        (map-set meal-distributions
            { meal-id: meal-id }
            (merge meal-dist { meal-rating: (some rating) })
        )
        
        (ok true)
    )
)

;; Set nutritional goals for school
(define-public (set-nutrition-goals (daily-calories uint) (daily-protein uint) (daily-fiber uint) (sodium-limit uint))
    (let
        (
            (program-info (unwrap! (map-get? meal-programs { school-address: tx-sender }) ERR_SCHOOL_NOT_REGISTERED))
        )
        (asserts! (get program-active program-info) ERR_MEAL_PROGRAM_INACTIVE)
        
        (map-set school-nutrition-goals
            { school-address: tx-sender }
            {
                daily-calorie-target: daily-calories,
                daily-protein-target: daily-protein,
                daily-fiber-target: daily-fiber,
                sodium-limit: sodium-limit,
                goal-achievement-rate: u0
            }
        )
        
        (ok true)
    )
)

;; Reset daily meal counts (called daily by system)
(define-public (reset-daily-meal-counts (student-ids (list 100 uint)))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        
        ;; Reset meal counts for all students
        (map reset-student-daily-count student-ids)
        
        (ok true)
    )
)

;; Toggle distribution status
(define-public (toggle-distribution-status)
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (var-set distribution-active (not (var-get distribution-active)))
        (ok (var-get distribution-active))
    )
)

;; Private functions

;; Reset daily meal count for a student
(define-private (reset-student-daily-count (student-id uint))
    (match (map-get? student-meal-records { student-id: student-id })
        student-record
            (map-set student-meal-records
                { student-id: student-id }
                (merge student-record { meals-received-today: u0 })
            )
        false
    )
)

