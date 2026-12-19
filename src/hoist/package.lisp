(in-package :cl-user)

(defpackage :crisp.hoist
  (:documentation "Common infrastructure for all Crisp hoisting tools")
  (:use :common-lisp)
  (:export
   ;; Metacrisp parsing
   #:parse-metacrisp-file
   #:metacrisp-kernels
   #:metacrisp-aliases
   #:metacrisp-structs
   #:metacrisp-records
   #:metacrisp-hardware-profile

   ;; Code generation base
   #:generate-preamble
   #:generate-typedefs
   #:generate-structs
   #:generate-main-scaffold

   ;; Utilities
   #:crisp-type-to-cpp-type
   #:format-cpp-identifier

   ;; Cell type helpers
   #:resolve-type-alias
   #:cell-type-p
   #:cell-base-type

   ;; Device vector type support
   #:%dvec-parse
   #:%dvec-cpp-scalar-type
   #:%emit-dvec-typedef
   #:%collect-dvec-types
   #:generate-cpp-dvec-typedefs

   ;; Helpers shared by both hoisters (moved from hoist-l0 / hoist-cuda, 2026-10-16)
   #:*mma-test-dims*
   #:*mma-input-counter*
   #:*mma-scale*
   #:*hoist-current-structs*
   #:%mma-out-dir-p
   #:%array-type-p
   #:%array-element-type
   #:%array-size
   #:%struct-base-type
   #:record-base-type
   #:find-record-def
   #:record-type-p
   #:tensor-type-p
   #:%tensor-compact-extents-strides
   #:%dispatch-sym-to-cpp-var
   #:%find-struct-def
   #:struct-type-p
   #:%struct-emit-fields
   ;; Endeavour 224: template struct instances and struct elements on the host
   #:%hoist-instance-struct-name
   #:%hoist-struct-def-by-cpp-name
   #:%hoist-struct-layout
   #:%hoist-emit-struct-fill-constructors
   ;; Endeavour 225 (BUG 192): 16-bit float struct members on both hosts
   #:%hoist-16bit-float-codec
   #:%hoist-emit-16bit-helpers
   #:%hoist-scalar-member-cpp-type
   #:%hoist-member-print-expr
   #:%hoist-fill-value-expr

   ;; Endeavour 190: --hoist-kernel=source, shared by both hoisters (source-mode.lisp)
   #:*hoist-kernel-source-mode*
   #:*hoist-kernel-sources*
   #:*hoist-kernel-flags*
   #:*hoist-current-kernel-name*
   #:*hoist-current-signature*
   #:*hoist-current-dispatch-info*
   #:%hk-extract-args
   #:%hk-c-string
   #:%hk-source-literal
   #:%hk-emit-embedded-sources
   #:%hk-param-roles
   #:%hk-slot-total
   #:%hk-check-argument-count
   #:%hk-emit-compile-and-slot-map
   #:%hk-strided-occupancy-p
   #:%hk-emit-launch-inputs
   #:%hk-emit-scratch-checks
   #:%hk-replace-all
   ;; Endeavour 193: the die and log reports
   #:*193-die-sites*
   #:*193-log-sites*
   #:%193-read-metacrisp-section
   #:%193-c-string
   #:%193-emit-log-value
   #:%193-emit-log-decode
   ;; Endeavour 222: soa-vector parameters
   #:soa-param-layout #:%soa-emit-layout-lambda #:%soa-member-cpp-type
   #:%soa-emit-fill #:%soa-emit-print))
