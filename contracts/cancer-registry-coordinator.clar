;; Cancer Registry Coordinator Smart Contract
;; Manages cancer diagnosis records, treatment protocols, patient outcomes, and research data

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-invalid-stage (err u106))

;; Data Variables
(define-data-var registry-admin principal contract-owner)
(define-data-var diagnosis-counter uint u0)
(define-data-var treatment-counter uint u0)
(define-data-var outcome-counter uint u0)
(define-data-var report-counter uint u0)

;; Data Maps

;; Patient Registry - stores basic patient information
(define-map patient-registry
    { patient-id: uint }
    {
        patient-principal: principal,
        registration-date: uint,
        authorized-providers: (list 10 principal),
        consent-research: bool,
        active: bool
    }
)

;; Diagnosis Records - comprehensive cancer diagnosis information
(define-map diagnosis-records
    { diagnosis-id: uint }
    {
        patient-id: uint,
        cancer-type: (string-ascii 50),
        cancer-stage: uint,
        diagnosis-date: uint,
        diagnosing-provider: principal,
        primary-site: (string-ascii 50),
        histology-code: uint,
        grade: uint,
        metastatic: bool,
        additional-notes: (string-utf8 256)
    }
)

;; Treatment Protocols - tracks treatment plans and execution
(define-map treatment-protocols
    { treatment-id: uint }
    {
        diagnosis-id: uint,
        treatment-type: (string-ascii 50),
        start-date: uint,
        end-date: (optional uint),
        protocol-name: (string-ascii 100),
        treating-provider: principal,
        dosage-info: (string-ascii 100),
        frequency: (string-ascii 50),
        status: (string-ascii 20),
        side-effects: (string-utf8 256)
    }
)

;; Patient Outcomes - monitors treatment results and survival data
(define-map patient-outcomes
    { outcome-id: uint }
    {
        patient-id: uint,
        diagnosis-id: uint,
        assessment-date: uint,
        response-status: (string-ascii 50),
        survival-status: (string-ascii 20),
        disease-free-months: uint,
        quality-of-life-score: uint,
        follow-up-date: (optional uint),
        recording-provider: principal,
        notes: (string-utf8 256)
    }
)

;; Research Data Aggregates - de-identified data for research
(define-map research-aggregates
    { aggregate-id: uint }
    {
        cancer-type: (string-ascii 50),
        stage-distribution: (list 5 uint),
        treatment-count: uint,
        average-survival-months: uint,
        total-cases: uint,
        date-generated: uint
    }
)

;; Registry Reports - institutional and regulatory reports
(define-map registry-reports
    { report-id: uint }
    {
        report-type: (string-ascii 50),
        reporting-period-start: uint,
        reporting-period-end: uint,
        total-diagnoses: uint,
        total-treatments: uint,
        total-outcomes: uint,
        generated-by: principal,
        generation-date: uint,
        report-hash: (buff 32)
    }
)

;; Authorization Maps
(define-map authorized-providers
    { provider: principal }
    { authorized: bool, institution: (string-ascii 100), role: (string-ascii 50) }
)

(define-map authorized-researchers
    { researcher: principal }
    { authorized: bool, institution: (string-ascii 100), clearance-level: uint }
)

;; Patient-specific Maps
(define-map patient-diagnoses
    { patient-id: uint }
    { diagnosis-ids: (list 20 uint) }
)

(define-map diagnosis-treatments
    { diagnosis-id: uint }
    { treatment-ids: (list 30 uint) }
)

;; Helper Functions

;; Check if caller is contract owner
(define-private (is-contract-owner)
    (is-eq tx-sender (var-get registry-admin))
)

;; Check if provider is authorized
(define-private (is-authorized-provider (provider principal))
    (default-to false (get authorized (map-get? authorized-providers { provider: provider })))
)

;; Check if researcher is authorized
(define-private (is-authorized-researcher (researcher principal))
    (default-to false (get authorized (map-get? authorized-researchers { researcher: researcher })))
)

;; Public Functions - Administrative

;; Authorize healthcare provider
(define-public (authorize-provider (provider principal) (institution (string-ascii 100)) (role (string-ascii 50)))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (ok (map-set authorized-providers
            { provider: provider }
            { authorized: true, institution: institution, role: role }
        ))
    )
)

;; Revoke provider authorization
(define-public (revoke-provider (provider principal))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (ok (map-set authorized-providers
            { provider: provider }
            { authorized: false, institution: "", role: "" }
        ))
    )
)

;; Authorize researcher
(define-public (authorize-researcher (researcher principal) (institution (string-ascii 100)) (clearance uint))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (ok (map-set authorized-researchers
            { researcher: researcher }
            { authorized: true, institution: institution, clearance-level: clearance }
        ))
    )
)

;; Public Functions - Patient Registration

;; Register new patient
(define-public (register-patient (patient-id uint) (patient-principal principal))
    (begin
        (asserts! (is-authorized-provider tx-sender) err-unauthorized)
        (asserts! (is-none (map-get? patient-registry { patient-id: patient-id })) err-already-exists)
        (ok (map-set patient-registry
            { patient-id: patient-id }
            {
                patient-principal: patient-principal,
                registration-date: block-height,
                authorized-providers: (list tx-sender),
                consent-research: false,
                active: true
            }
        ))
    )
)

;; Update patient consent for research
(define-public (update-research-consent (patient-id uint) (consent bool))
    (let
        (
            (patient (unwrap! (map-get? patient-registry { patient-id: patient-id }) err-not-found))
        )
        (asserts! (is-authorized-provider tx-sender) err-unauthorized)
        (ok (map-set patient-registry
            { patient-id: patient-id }
            (merge patient { consent-research: consent })
        ))
    )
)

;; Public Functions - Diagnosis Management

;; Record new cancer diagnosis
(define-public (record-diagnosis 
    (patient-id uint)
    (cancer-type (string-ascii 50))
    (stage uint)
    (primary-site (string-ascii 50))
    (histology uint)
    (grade uint)
    (metastatic bool)
    (notes (string-utf8 256)))
    (let
        (
            (diagnosis-id (+ (var-get diagnosis-counter) u1))
            (patient (unwrap! (map-get? patient-registry { patient-id: patient-id }) err-not-found))
        )
        (asserts! (is-authorized-provider tx-sender) err-unauthorized)
        (asserts! (<= stage u4) err-invalid-stage)
        (asserts! (<= grade u4) err-invalid-input)
        
        (map-set diagnosis-records
            { diagnosis-id: diagnosis-id }
            {
                patient-id: patient-id,
                cancer-type: cancer-type,
                cancer-stage: stage,
                diagnosis-date: block-height,
                diagnosing-provider: tx-sender,
                primary-site: primary-site,
                histology-code: histology,
                grade: grade,
                metastatic: metastatic,
                additional-notes: notes
            }
        )
        
        ;; Update patient-diagnoses mapping
        (let
            (
                (existing-diagnoses (default-to { diagnosis-ids: (list) } 
                    (map-get? patient-diagnoses { patient-id: patient-id })))
            )
            (map-set patient-diagnoses
                { patient-id: patient-id }
                { diagnosis-ids: (unwrap! (as-max-len? 
                    (append (get diagnosis-ids existing-diagnoses) diagnosis-id) u20) err-invalid-input) }
            )
        )
        
        (var-set diagnosis-counter diagnosis-id)
        (ok diagnosis-id)
    )
)

;; Public Functions - Treatment Management

;; Record treatment protocol
(define-public (record-treatment
    (diagnosis-id uint)
    (treatment-type (string-ascii 50))
    (protocol-name (string-ascii 100))
    (dosage (string-ascii 100))
    (frequency (string-ascii 50)))
    (let
        (
            (treatment-id (+ (var-get treatment-counter) u1))
            (diagnosis (unwrap! (map-get? diagnosis-records { diagnosis-id: diagnosis-id }) err-not-found))
        )
        (asserts! (is-authorized-provider tx-sender) err-unauthorized)
        
        (map-set treatment-protocols
            { treatment-id: treatment-id }
            {
                diagnosis-id: diagnosis-id,
                treatment-type: treatment-type,
                start-date: block-height,
                end-date: none,
                protocol-name: protocol-name,
                treating-provider: tx-sender,
                dosage-info: dosage,
                frequency: frequency,
                status: "active",
                side-effects: u""
            }
        )
        
        ;; Update diagnosis-treatments mapping
        (let
            (
                (existing-treatments (default-to { treatment-ids: (list) }
                    (map-get? diagnosis-treatments { diagnosis-id: diagnosis-id })))
            )
            (map-set diagnosis-treatments
                { diagnosis-id: diagnosis-id }
                { treatment-ids: (unwrap! (as-max-len?
                    (append (get treatment-ids existing-treatments) treatment-id) u30) err-invalid-input) }
            )
        )
        
        (var-set treatment-counter treatment-id)
        (ok treatment-id)
    )
)

;; Update treatment status
(define-public (update-treatment-status (treatment-id uint) (new-status (string-ascii 20)))
    (let
        (
            (treatment (unwrap! (map-get? treatment-protocols { treatment-id: treatment-id }) err-not-found))
        )
        (asserts! (is-authorized-provider tx-sender) err-unauthorized)
        (ok (map-set treatment-protocols
            { treatment-id: treatment-id }
            (merge treatment { 
                status: new-status,
                end-date: (if (or (is-eq new-status "completed") (is-eq new-status "discontinued"))
                    (some block-height)
                    none)
            })
        ))
    )
)

;; Public Functions - Outcome Tracking

;; Record patient outcome
(define-public (record-outcome
    (patient-id uint)
    (diagnosis-id uint)
    (response-status (string-ascii 50))
    (survival-status (string-ascii 20))
    (disease-free-months uint)
    (qol-score uint)
    (notes (string-utf8 256)))
    (let
        (
            (outcome-id (+ (var-get outcome-counter) u1))
            (diagnosis (unwrap! (map-get? diagnosis-records { diagnosis-id: diagnosis-id }) err-not-found))
        )
        (asserts! (is-authorized-provider tx-sender) err-unauthorized)
        (asserts! (<= qol-score u100) err-invalid-input)
        
        (map-set patient-outcomes
            { outcome-id: outcome-id }
            {
                patient-id: patient-id,
                diagnosis-id: diagnosis-id,
                assessment-date: block-height,
                response-status: response-status,
                survival-status: survival-status,
                disease-free-months: disease-free-months,
                quality-of-life-score: qol-score,
                follow-up-date: none,
                recording-provider: tx-sender,
                notes: notes
            }
        )
        
        (var-set outcome-counter outcome-id)
        (ok outcome-id)
    )
)

;; Public Functions - Research & Reporting

;; Generate research aggregate
(define-public (generate-research-aggregate
    (aggregate-id uint)
    (cancer-type (string-ascii 50))
    (stages (list 5 uint))
    (treatment-count uint)
    (avg-survival uint)
    (total-cases uint))
    (begin
        (asserts! (is-authorized-researcher tx-sender) err-unauthorized)
        (ok (map-set research-aggregates
            { aggregate-id: aggregate-id }
            {
                cancer-type: cancer-type,
                stage-distribution: stages,
                treatment-count: treatment-count,
                average-survival-months: avg-survival,
                total-cases: total-cases,
                date-generated: block-height
            }
        ))
    )
)

;; Generate registry report
(define-public (generate-registry-report
    (report-type (string-ascii 50))
    (period-start uint)
    (period-end uint)
    (diagnoses-count uint)
    (treatments-count uint)
    (outcomes-count uint)
    (report-hash (buff 32)))
    (let
        (
            (report-id (+ (var-get report-counter) u1))
        )
        (asserts! (or (is-contract-owner) (is-authorized-provider tx-sender)) err-unauthorized)
        
        (map-set registry-reports
            { report-id: report-id }
            {
                report-type: report-type,
                reporting-period-start: period-start,
                reporting-period-end: period-end,
                total-diagnoses: diagnoses-count,
                total-treatments: treatments-count,
                total-outcomes: outcomes-count,
                generated-by: tx-sender,
                generation-date: block-height,
                report-hash: report-hash
            }
        )
        
        (var-set report-counter report-id)
        (ok report-id)
    )
)

;; Read-only Functions

;; Get diagnosis details
(define-read-only (get-diagnosis (diagnosis-id uint))
    (map-get? diagnosis-records { diagnosis-id: diagnosis-id })
)

;; Get treatment details
(define-read-only (get-treatment (treatment-id uint))
    (map-get? treatment-protocols { treatment-id: treatment-id })
)

;; Get outcome details
(define-read-only (get-outcome (outcome-id uint))
    (map-get? patient-outcomes { outcome-id: outcome-id })
)

;; Get patient diagnoses
(define-read-only (get-patient-diagnoses (patient-id uint))
    (map-get? patient-diagnoses { patient-id: patient-id })
)

;; Get diagnosis treatments
(define-read-only (get-diagnosis-treatments (diagnosis-id uint))
    (map-get? diagnosis-treatments { diagnosis-id: diagnosis-id })
)

;; Get research aggregate
(define-read-only (get-research-aggregate (aggregate-id uint))
    (map-get? research-aggregates { aggregate-id: aggregate-id })
)

;; Get registry report
(define-read-only (get-registry-report (report-id uint))
    (map-get? registry-reports { report-id: report-id })
)

;; Get current counters
(define-read-only (get-counters)
    {
        diagnoses: (var-get diagnosis-counter),
        treatments: (var-get treatment-counter),
        outcomes: (var-get outcome-counter),
        reports: (var-get report-counter)
    }
)

;; Check provider authorization
(define-read-only (check-provider-auth (provider principal))
    (is-authorized-provider provider)
)

;; Check researcher authorization
(define-read-only (check-researcher-auth (researcher principal))
    (is-authorized-researcher researcher)
)
