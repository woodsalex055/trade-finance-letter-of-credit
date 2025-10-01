;; title: trade-credit
;; version:
;; summary:
;; description:

;; traits
;; Trade Credit Smart Contract
;; Digital Letter of Credit Platform for International Trade Finance
;; Automates multi-party trade finance workflows with compliance checks

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED u100)
(define-constant ERR_INVALID_STATUS u101)
(define-constant ERR_INSUFFICIENT_FUNDS u102)
(define-constant ERR_ALREADY_EXISTS u103)
(define-constant ERR_NOT_FOUND u104)
(define-constant ERR_EXPIRED u105)
(define-constant ERR_INVALID_DOCUMENTS u106)
(define-constant ERR_INVALID_AMOUNT u107)
(define-constant ERR_INVALID_PARTY u108)

;; Letter of Credit Status Types
(define-constant STATUS_DRAFT u0)
(define-constant STATUS_ISSUED u1)
(define-constant STATUS_AMENDED u2)
(define-constant STATUS_ADVICED u3)
(define-constant STATUS_CONFIRMED u4)
(define-constant STATUS_DOCUMENTS_PRESENTED u5)
(define-constant STATUS_DOCUMENTS_ACCEPTED u6)
(define-constant STATUS_DOCUMENTS_REJECTED u7)
(define-constant STATUS_PAYMENT_EXECUTED u8)
(define-constant STATUS_CLOSED u9)

;; Data Variables
(define-data-var next-lc-id uint u1)
(define-data-var total-value uint u0)
(define-data-var total-transactions uint u0)

;; Letter of Credit Structure
(define-map letters-of-credit
  { lc-id: uint }
  {
    issuer: principal,
    beneficiary: principal,
    applicant: principal,
    advising-bank: (optional principal),
    confirming-bank: (optional principal),
    amount: uint,
    currency: (string-ascii 3),
    issue-date: uint,
    expiry-date: uint,
    latest-shipment: uint,
    status: uint,
    description: (string-ascii 500),
    payment-terms: (string-ascii 200),
    documents-required: (list 10 (string-ascii 100)),
    created-at: uint,
    last-modified: uint
  }
)

;; Document Submissions
(define-map document-submissions
  { lc-id: uint, submission-id: uint }
  {
    submitter: principal,
    documents: (list 10 (string-ascii 200)),
    submission-date: uint,
    verified: bool,
    verified-by: (optional principal),
    verification-date: (optional uint),
    comments: (string-ascii 300)
  }
)

;; Payment Records
(define-map payments
  { lc-id: uint }
  {
    amount-paid: uint,
    payment-date: uint,
    paid-by: principal,
    paid-to: principal,
    transaction-ref: (string-ascii 100)
  }
)

;; Amendments
(define-map amendments
  { lc-id: uint, amendment-id: uint }
  {
    amended-by: principal,
    amendment-date: uint,
    changes: (string-ascii 500),
    approved-by-beneficiary: bool,
    approved-by-applicant: bool
  }
)

;; Compliance Records
(define-map compliance-checks
  { lc-id: uint }
  {
    aml-check: bool,
    sanctions-check: bool,
    regulatory-approval: bool,
    checked-by: principal,
    check-date: uint,
    notes: (string-ascii 300)
  }
)

;; Authorized Banks
(define-map authorized-banks principal bool)

;; Document submission counter
(define-map lc-submission-counter uint uint)
(define-map lc-amendment-counter uint uint)

;; Read-only Functions

;; Get letter of credit details
(define-read-only (get-letter-of-credit (lc-id uint))
  (map-get? letters-of-credit { lc-id: lc-id })
)

;; Get document submissions for an LC
(define-read-only (get-document-submission (lc-id uint) (submission-id uint))
  (map-get? document-submissions { lc-id: lc-id, submission-id: submission-id })
)

;; Get payment record
(define-read-only (get-payment (lc-id uint))
  (map-get? payments { lc-id: lc-id })
)

;; Get amendment details
(define-read-only (get-amendment (lc-id uint) (amendment-id uint))
  (map-get? amendments { lc-id: lc-id, amendment-id: amendment-id })
)

;; Get compliance status
(define-read-only (get-compliance-status (lc-id uint))
  (map-get? compliance-checks { lc-id: lc-id })
)

;; Check if bank is authorized
(define-read-only (is-authorized-bank (bank principal))
  (default-to false (map-get? authorized-banks bank))
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-lcs: (- (var-get next-lc-id) u1),
    total-value: (var-get total-value),
    total-transactions: (var-get total-transactions)
  }
)

;; Public Functions

;; Initialize contract and authorize first bank
(define-public (initialize)
  (begin
    (try! (authorize-bank tx-sender))
    (ok true)
  )
)

;; Authorize a bank to participate in trade finance
(define-public (authorize-bank (bank principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) (err ERR_NOT_AUTHORIZED))
    (ok (map-set authorized-banks bank true))
  )
)

;; Issue a new letter of credit
(define-public (issue-letter-of-credit
  (beneficiary principal)
  (applicant principal)
  (amount uint)
  (currency (string-ascii 3))
  (expiry-date uint)
  (latest-shipment uint)
  (description (string-ascii 500))
  (payment-terms (string-ascii 200))
  (documents-required (list 10 (string-ascii 100)))
  )
  (let
    (
      (lc-id (var-get next-lc-id))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (begin
      ;; Verify issuer is authorized bank
      (asserts! (is-authorized-bank tx-sender) (err ERR_NOT_AUTHORIZED))
      ;; Verify amount is positive
      (asserts! (> amount u0) (err ERR_INVALID_AMOUNT))
      ;; Verify expiry date is in future
      (asserts! (> expiry-date current-time) (err ERR_EXPIRED))
      ;; Verify valid parties
      (asserts! (not (is-eq beneficiary applicant)) (err ERR_INVALID_PARTY))
      
      ;; Create letter of credit
      (map-set letters-of-credit
        { lc-id: lc-id }
        {
          issuer: tx-sender,
          beneficiary: beneficiary,
          applicant: applicant,
          advising-bank: none,
          confirming-bank: none,
          amount: amount,
          currency: currency,
          issue-date: current-time,
          expiry-date: expiry-date,
          latest-shipment: latest-shipment,
          status: STATUS_ISSUED,
          description: description,
          payment-terms: payment-terms,
          documents-required: documents-required,
          created-at: current-time,
          last-modified: current-time
        }
      )
      
      ;; Initialize counters
      (map-set lc-submission-counter lc-id u0)
      (map-set lc-amendment-counter lc-id u0)
      
      ;; Update contract stats
      (var-set next-lc-id (+ lc-id u1))
      (var-set total-value (+ (var-get total-value) amount))
      (var-set total-transactions (+ (var-get total-transactions) u1))
      
      (ok lc-id)
    )
  )
)

;; Submit documents for a letter of credit
(define-public (submit-documents
  (lc-id uint)
  (documents (list 10 (string-ascii 200)))
  (comments (string-ascii 300))
  )
  (let
    (
      (lc (unwrap! (get-letter-of-credit lc-id) (err ERR_NOT_FOUND)))
      (submission-id (+ (default-to u0 (map-get? lc-submission-counter lc-id)) u1))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (begin
      ;; Verify submitter is beneficiary
      (asserts! (is-eq tx-sender (get beneficiary lc)) (err ERR_NOT_AUTHORIZED))
      ;; Verify LC is in correct status
      (asserts! (or (is-eq (get status lc) STATUS_ISSUED) 
                   (is-eq (get status lc) STATUS_CONFIRMED)) (err ERR_INVALID_STATUS))
      ;; Verify not expired
      (asserts! (< current-time (get expiry-date lc)) (err ERR_EXPIRED))
      ;; Verify documents provided
      (asserts! (> (len documents) u0) (err ERR_INVALID_DOCUMENTS))
      
      ;; Record document submission
      (map-set document-submissions
        { lc-id: lc-id, submission-id: submission-id }
        {
          submitter: tx-sender,
          documents: documents,
          submission-date: current-time,
          verified: false,
          verified-by: none,
          verification-date: none,
          comments: comments
        }
      )
      
      ;; Update submission counter
      (map-set lc-submission-counter lc-id submission-id)
      
      ;; Update LC status
      (map-set letters-of-credit
        { lc-id: lc-id }
        (merge lc { status: STATUS_DOCUMENTS_PRESENTED, last-modified: current-time })
      )
      
      (ok submission-id)
    )
  )
)

;; Verify and accept/reject documents
(define-public (verify-documents
  (lc-id uint)
  (submission-id uint)
  (accept bool)
  (verification-comments (string-ascii 300))
  )
  (let
    (
      (lc (unwrap! (get-letter-of-credit lc-id) (err ERR_NOT_FOUND)))
      (submission (unwrap! (get-document-submission lc-id submission-id) (err ERR_NOT_FOUND)))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (begin
      ;; Verify verifier is issuing bank or advising bank
      (asserts! (or (is-eq tx-sender (get issuer lc))
                   (is-eq (some tx-sender) (get advising-bank lc))) (err ERR_NOT_AUTHORIZED))
      ;; Verify documents haven't been verified yet
      (asserts! (not (get verified submission)) (err ERR_INVALID_STATUS))
      
      ;; Update document submission
      (map-set document-submissions
        { lc-id: lc-id, submission-id: submission-id }
        (merge submission {
          verified: true,
          verified-by: (some tx-sender),
          verification-date: (some current-time),
          comments: verification-comments
        })
      )
      
      ;; Update LC status based on acceptance
      (map-set letters-of-credit
        { lc-id: lc-id }
        (merge lc {
          status: (if accept STATUS_DOCUMENTS_ACCEPTED STATUS_DOCUMENTS_REJECTED),
          last-modified: current-time
        })
      )
      
      (ok accept)
    )
  )
)

;; Execute payment for accepted documents
(define-public (execute-payment
  (lc-id uint)
  (transaction-ref (string-ascii 100))
  )
  (let
    (
      (lc (unwrap! (get-letter-of-credit lc-id) (err ERR_NOT_FOUND)))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (begin
      ;; Verify caller is authorized to pay
      (asserts! (or (is-eq tx-sender (get issuer lc))
                   (is-eq tx-sender (get applicant lc))) (err ERR_NOT_AUTHORIZED))
      ;; Verify documents are accepted
      (asserts! (is-eq (get status lc) STATUS_DOCUMENTS_ACCEPTED) (err ERR_INVALID_STATUS))
      
      ;; Record payment
      (map-set payments
        { lc-id: lc-id }
        {
          amount-paid: (get amount lc),
          payment-date: current-time,
          paid-by: tx-sender,
          paid-to: (get beneficiary lc),
          transaction-ref: transaction-ref
        }
      )
      
      ;; Update LC status to completed
      (map-set letters-of-credit
        { lc-id: lc-id }
        (merge lc {
          status: STATUS_PAYMENT_EXECUTED,
          last-modified: current-time
        })
      )
      
      (ok true)
    )
  )
)

;; Perform compliance checks
(define-public (perform-compliance-check
  (lc-id uint)
  (aml-check bool)
  (sanctions-check bool)
  (regulatory-approval bool)
  (notes (string-ascii 300))
  )
  (let
    (
      (lc (unwrap! (get-letter-of-credit lc-id) (err ERR_NOT_FOUND)))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (begin
      ;; Verify caller is authorized bank
      (asserts! (is-authorized-bank tx-sender) (err ERR_NOT_AUTHORIZED))
      
      ;; Record compliance check
      (map-set compliance-checks
        { lc-id: lc-id }
        {
          aml-check: aml-check,
          sanctions-check: sanctions-check,
          regulatory-approval: regulatory-approval,
          checked-by: tx-sender,
          check-date: current-time,
          notes: notes
        }
      )
      
      (ok true)
    )
  )
)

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

