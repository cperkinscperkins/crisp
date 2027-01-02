# Crisp Language Specification


## CRISP - Lisp for developing GPU Kernels
- [Overview](01_crisp_lisp_for_developing_gpu_kernels/01_overview.md)
- [Major Features of the Crisp language and tools](01_crisp_lisp_for_developing_gpu_kernels/02_major_features_of_the_crisp_language_and_tools.md)
- [Differences From Lisp](01_crisp_lisp_for_developing_gpu_kernels/03_differences_from_lisp.md)
- [Commonalities with C++](01_crisp_lisp_for_developing_gpu_kernels/04_commonalities_with_c.md)

## Thread Level / Grid Level / Dispatch ✅
- [Why This is Different from C++/CUDA](02_thread_level_grid_level_dispatch/01_why_this_is_different_from_ccuda.md)

## Terminology: Storage Handles ✅

## Top Level Execution Constructs ✅
- [`def-kernel` ✅](04_top_level_execution_constructs/01_def_kernel.md)
- [`def-function` ✅](04_top_level_execution_constructs/02_def_function.md)
- [`def-grid-function` ✅](04_top_level_execution_constructs/03_def_grid_function.md)

## Return Storage Handle Pattern `&out` ✅
- [`&out` and differentiation ✅](05_return_storage_handle_pattern_out/01_out_and_differentiation.md)
- [`&out` and performance ✅](05_return_storage_handle_pattern_out/02_out_and_performance.md)

## Argument Passing and Side Channels ✅

## Crisp Types ✅
- [Base Numeric Types ✅](07_crisp_types/01_base_numeric_types.md)
- [Type Limits: `type-min`, `type-max`, `type-infinity` ✅](07_crisp_types/02_type_limits_type_min_type_max_type_infinity.md)
- [Vector Numeric Types ✅](07_crisp_types/03_vector_numeric_types.md)
- [Numeric Type Promotion, Casting, Conversion ✅](07_crisp_types/04_numeric_type_promotion_casting_conversion.md)
- [Quantized Integers, Microfloats and Complex Numbers ✅](07_crisp_types/05_quantized_integers_microfloats_and_complex_numbers.md)
- [Other Basic Types](07_crisp_types/06_other_basic_types.md)
- [Declaring Types - Functions ✅](07_crisp_types/07_declaring_types_functions.md)
- [Function Overloading ✅](07_crisp_types/08_function_overloading.md)
- [Recursion Disallowed ✅](07_crisp_types/09_recursion_disallowed.md)
- [Declaring Types - Kernels ✅](07_crisp_types/10_declaring_types_kernels.md)
- [Implementation Notes](07_crisp_types/11_implementation_notes.md)
- [member data rules](07_crisp_types/12_member_data_rules.md)
- [layout and alignment](07_crisp_types/13_layout_and_alignment.md)
- [type constraints: is-XXXX?](07_crisp_types/14_type_constraints_is_xxxx.md)
- [compile-time properties](07_crisp_types/15_compile_time_properties.md)
- [type names vs. type constructors](07_crisp_types/16_type_names_vs_type_constructors.md)
- [member access: `XXXX~`](07_crisp_types/17_member_access_xxxx.md)
- [def-setter ✅](07_crisp_types/18_def_setter.md)
- [def-record ✅](07_crisp_types/19_def_record.md)
- [Array Type ✅](07_crisp_types/20_array_type.md)
- [Incomplete Types ✅](07_crisp_types/21_incomplete_types.md)
- [Template Types ✅](07_crisp_types/22_template_types.md)
- [def-type-function ✅](07_crisp_types/23_def_type_function.md)
- [def-constraint ✅](07_crisp_types/24_def_constraint.md)

## GPU Memory ⚠️

## Storage Handle Types ✅
- [Alignment ✅](09_storage_handle_types/01_alignment.md)
- [Contiguity  (aka row-major vs col-major) ✅](09_storage_handle_types/02_contiguity_aka_row_major_vs_col_major.md)
- [Storage Properties ✅](09_storage_handle_types/03_storage_properties.md)
- [Cell Properties ✅](09_storage_handle_types/04_cell_properties.md)
- [Vector / Matrix /Tensor Properties ✅](09_storage_handle_types/05_vector_matrix_tensor_properties.md)
- [Element Access ✅](09_storage_handle_types/06_element_access.md)
- [Helper Functions ✅](09_storage_handle_types/07_helper_functions.md)
- [Member Data Rules ✅](09_storage_handle_types/08_member_data_rules.md)
- [Storage Handle Type Definitions ✅](09_storage_handle_types/09_storage_handle_type_definitions.md)
- [Storage Handle Arguments for Kernels ✅](09_storage_handle_types/10_storage_handle_arguments_for_kernels.md)
- [Creating Storage Handle Views ✅](09_storage_handle_types/11_creating_storage_handle_views.md)
- [Reduce Boilerplate: `in-XXXX` and `out-XXXX` ✅](09_storage_handle_types/12_reduce_boilerplate_in_xxxx_and_out_xxxx.md)
- [soa-vector 📝](09_storage_handle_types/13_soa_vector.md)
- [def-parameter ✅](09_storage_handle_types/14_def_parameter.md)
- [Side Channel Storage Handles ✅](09_storage_handle_types/15_side_channel_storage_handles.md)
- [Tensors & Matrices ✅](09_storage_handle_types/16_tensors_matrices.md)
- [Matrices ✅](09_storage_handle_types/17_matrices.md)
- [Type Aliases and Type Constructors ✅](09_storage_handle_types/18_type_aliases_and_type_constructors.md)
- [Derived Types ✅](09_storage_handle_types/19_derived_types.md)
- [First Order Functions, Type Declarations ✅](09_storage_handle_types/20_first_order_functions_type_declarations.md)
- [No First Order Types ✅](09_storage_handle_types/21_no_first_order_types.md)
- [Enumerations ✅](09_storage_handle_types/22_enumerations.md)

## `let` ✅

## `set!` ✅

## `declare` ⚠️
- [`declare` and templates 📝](12_declare/01_declare_and_templates.md)
- [Other `declare` directives](12_declare/02_other_declare_directives.md)
- [For `defmacro` writers](12_declare/03_for_defmacro_writers.md)
- [For Static Analysis 📝](12_declare/04_for_static_analysis.md)

## Control Flow ✅
- [when-thread-is ✅](13_control_flow/01_when_thread_is.md)
- [when-thread-in-group-is / when-group-is ✅](13_control_flow/02_when_thread_in_group_is_when_group_is.md)
- [when-thread-in-warp-is ✅](13_control_flow/03_when_thread_in_warp_is.md)
- [when-is-last-workgroup ✅](13_control_flow/04_when_is_last_workgroup.md)
- [Hoisting and Enqueing a Kernel ⚠️](13_control_flow/05_hoisting_and_enqueing_a_kernel.md)
- [Latency Hiding - warp sizes and workgroup sizes ✅](13_control_flow/06_latency_hiding_warp_sizes_and_workgroup_sizes.md)
- [One Thread Per Element ✅](13_control_flow/07_one_thread_per_element.md)
- [Looping - Grid Stride ✅](13_control_flow/08_looping_grid_stride.md)
- [General Purpose: `tensor-stride`, `grid-stride`,  `tile-stride` and `hardware-stride` ✅](13_control_flow/09_general_purpose_tensor_stride_grid_stride_tile_stride_and_hardware_stride.md)
- [workgroup-stride ✅](13_control_flow/10_workgroup_stride.md)
- [Looping -- Uniform Loops ✅](13_control_flow/11_looping_uniform_loops.md)
- [Looping Constructs ✅](13_control_flow/12_looping_constructs.md)
- [Grid Level Operations ✅](13_control_flow/13_grid_level_operations.md)
- [Workgroup Level Operations ✅](13_control_flow/14_workgroup_level_operations.md)
- [Barriers and Fences ✅](13_control_flow/15_barriers_and_fences.md)
- [Sum a Vector using Local Memory ✅](13_control_flow/16_sum_a_vector_using_local_memory.md)
- [Warps & Shuffles ✅](13_control_flow/17_warps_shuffles.md)
- [Sum a Vector using Warps and Shuffles ✅](13_control_flow/18_sum_a_vector_using_warps_and_shuffles.md)

## Bit Twiddling Operations 📝
- [`op-popcount` 📝](14_bit_twiddling_operations/01_op_popcount.md)
- [`op-count-leading-zeros` / `op-count-trailing-zeros` 📝](14_bit_twiddling_operations/02_op_count_leading_zeros_op_count_trailing_zeros.md)
- [`op-find-msb` / `op-find-lsb` 📝](14_bit_twiddling_operations/03_op_find_msb_op_find_lsb.md)
- [`op-bit-reverse` ✅](14_bit_twiddling_operations/04_op_bit_reverse.md)
- [`op-bitfield-extract` / `op-bitfield-insert` 📝](14_bit_twiddling_operations/05_op_bitfield_extract_op_bitfield_insert.md)

## Branching ✅
- [Cost of Divergent Branching](15_branching/01_cost_of_divergent_branching.md)

## Higher Order Function Operations ✅
- [Compile Time Resolution ✅](16_higher_order_function_operations/01_compile_time_resolution.md)
- [map-stride 📝](16_higher_order_function_operations/02_map_stride.md)
- [Invoking Functions: `funcall` ✅](16_higher_order_function_operations/03_invoking_functions_funcall.md)

## **Reductions: Shop Local, Act Global 📝**

## **Phase 1: The Micro Strategies (Intra-Workgroup)**
- [`reduce-warp` ✅](18_phase_1_the_micro_strategies_intra_workgroup/01_reduce_warp.md)
- [`reduce-workgroup` ✅](18_phase_1_the_micro_strategies_intra_workgroup/02_reduce_workgroup.md)

## **Phase 2: The Macro Strategies (Inter-Workgroup)**
- [**Phase 2 Trade-off Matrix**](19_phase_2_the_macro_strategies_inter_workgroup/01_phase_2_trade_off_matrix.md)
- [`grid-reduce-atomic!` ✅](19_phase_2_the_macro_strategies_inter_workgroup/02_grid_reduce_atomic.md)
- [`grid-reduce-cas!` ✅](19_phase_2_the_macro_strategies_inter_workgroup/03_grid_reduce_cas.md)
- [`grid-reduce-last-man!` ✅](19_phase_2_the_macro_strategies_inter_workgroup/04_grid_reduce_last_man.md)
- [`grid-reduce-second-stage!` ✅](19_phase_2_the_macro_strategies_inter_workgroup/05_grid_reduce_second_stage.md)
- [`Strategy D: Cooperative Grid Sync (Hardware Dependent)`](19_phase_2_the_macro_strategies_inter_workgroup/06_strategy_d_cooperative_grid_sync_hardware_dependent.md)

## **Matchy Matchy: Putting it Together**

## Full Reductions Made Easy: strategy
- [`grid-reduce!` ✅](21_full_reductions_made_easy_strategy/01_grid_reduce.md)

## **Reducing Several Variables at Once ✅**
- [Clauses](22_reducing_several_variables_at_once/01_clauses.md)
- [Per-Variable vs. Per-Reduction Arguments](22_reducing_several_variables_at_once/02_per_variable_vs_per_reduction_arguments.md)
- [Signatures](22_reducing_several_variables_at_once/03_signatures.md)
- [1. Independent Reductions](22_reducing_several_variables_at_once/04_1_independent_reductions.md)
- [2. Dependent Reductions](22_reducing_several_variables_at_once/05_2_dependent_reductions.md)
- [3. The Workgroup Level](22_reducing_several_variables_at_once/06_3_the_workgroup_level.md)
- [4. The Grid Level (`grid-reduce!`)](22_reducing_several_variables_at_once/07_4_the_grid_level_grid_reduce.md)
- [Disposition of the Variables](22_reducing_several_variables_at_once/08_disposition_of_the_variables.md)
- [Choosing the Identity and Function](22_reducing_several_variables_at_once/09_choosing_the_identity_and_function.md)

## **The Vector API**
- [`reduce-vec` ✅](23_the_vector_api/01_reduce_vec.md)
- [**Binop-Type, Commutativity and Associativity ✅**](23_the_vector_api/02_binop_type_commutativity_and_associativity.md)

## Boolean Reductions 📝
- [`all?` / `none?` 📝](24_boolean_reductions/01_all_none.md)
- [`any?` 📝](24_boolean_reductions/02_any.md)

## Segmented Reduction ✅
- [`reduce-segments` ✅](25_segmented_reduction/01_reduce_segments.md)
- [`reduce-segments-by-flags` ✅ and `offsets-from-flags` ✅](25_segmented_reduction/02_reduce_segments_by_flags_and_offsets_from_flags.md)
- [Segmented reductions and autodiff ✅](25_segmented_reduction/03_segmented_reductions_and_autodiff.md)

## Filtering / Prefix-Sum Scan ✅
- [`scan-warp` ✅ and `scan-workgroup` ✅](26_filtering_prefix_sum_scan/01_scan_warp_and_scan_workgroup.md)
- [`scan-vec` ✅](26_filtering_prefix_sum_scan/02_scan_vec.md)
- [Scans and autodiff ✅](26_filtering_prefix_sum_scan/03_scans_and_autodiff.md)
- [`filter` 📝](26_filtering_prefix_sum_scan/04_filter.md)

## Gather / Scatter 📝

## Sorting ✅
- [`sort-workgroup!` ✅](28_sorting/01_sort_workgroup.md)
- [Sorting a whole vector ✅](28_sorting/02_sorting_a_whole_vector.md)

## Atomics ⚠️
- [Atomic Operations ✅](29_atomics/01_atomic_operations.md)

## Vector and Tensor Operations 📝
- [`fill` and `iota` 📝](30_vector_and_tensor_operations/01_fill_and_iota.md)
- [`copy` 📝](30_vector_and_tensor_operations/02_copy.md)
- [dot product 📝](30_vector_and_tensor_operations/03_dot_product.md)
- [matrix multiplication (matmul) 📝](30_vector_and_tensor_operations/04_matrix_multiplication_matmul.md)
- [Matrix Vector Multiply `(m*v M v)` 📝](30_vector_and_tensor_operations/05_matrix_vector_multiply_mv_m_v.md)
- [Convolution 📝](30_vector_and_tensor_operations/06_convolution.md)

## Math Operations & Arithmetic ✅
- [Floating Point Precision ✅](31_math_operations_arithmetic/01_floating_point_precision.md)
- [Floating Point Only Operations ✅](31_math_operations_arithmetic/02_floating_point_only_operations.md)
- [Transcendental Functions ✅](31_math_operations_arithmetic/03_transcendental_functions.md)
- [Floating Point and Integer Operations ✅](31_math_operations_arithmetic/04_floating_point_and_integer_operations.md)
- [Integer Only Operations ✅](31_math_operations_arithmetic/05_integer_only_operations.md)
- [Integer Division ✅](31_math_operations_arithmetic/06_integer_division.md)
- [Hardware Supported Math Operations ✅](31_math_operations_arithmetic/07_hardware_supported_math_operations.md)

## Quantized Integers ✅
- [def-qint ✅](32_quantized_integers/01_def_qint.md)
- [Accumulator Types: set-accum, accum, base ✅](32_quantized_integers/02_accumulator_types_set_accum_accum_base.md)
- [def-qint-product ✅](32_quantized_integers/03_def_qint_product.md)
- [Conversions ✅](32_quantized_integers/04_conversions.md)
- [Operations ✅](32_quantized_integers/05_operations.md)
- [Refused at compile time ✅](32_quantized_integers/06_refused_at_compile_time.md)
- [`to-sat` ✅](32_quantized_integers/07_to_sat.md)
- [The Tile-Level Path: Integer MMA ✅](32_quantized_integers/08_the_tile_level_path_integer_mma.md)
- [Quantized Integers and Autodiff ✅](32_quantized_integers/09_quantized_integers_and_autodiff.md)

## Low Precision Floats ("microfloats") ✅
- [Format Wars](33_low_precision_floats_microfloats/01_format_wars.md)
- [Microfloat Formats ✅](33_low_precision_floats_microfloats/02_microfloat_formats.md)
- [def-microfloat-block ✅](33_low_precision_floats_microfloats/03_def_microfloat_block.md)
- [Records Can Hold Storage Handles ✅](33_low_precision_floats_microfloats/04_records_can_hold_storage_handles.md)
- [Operations ✅](33_low_precision_floats_microfloats/05_operations.md)
- [quantize-to-XXXX ✅](33_low_precision_floats_microfloats/06_quantize_to_xxxx.md)
- [dequantize-from-XXXX ✅](33_low_precision_floats_microfloats/07_dequantize_from_xxxx.md)
- [element-wise access ✅](33_low_precision_floats_microfloats/08_element_wise_access.md)
- [fake-quant-XXXX ✅](33_low_precision_floats_microfloats/09_fake_quant_xxxx.md)
- [Microfloats and Autodiff ✅](33_low_precision_floats_microfloats/10_microfloats_and_autodiff.md)
- [Refused at compile time ✅](33_low_precision_floats_microfloats/11_refused_at_compile_time.md)

## Complex Numbers ✅
- [Making and reading a complex ✅](34_complex_numbers/01_making_and_reading_a_complex.md)
- [Functions ✅](34_complex_numbers/02_functions.md)
- [Arithmetic ✅](34_complex_numbers/03_arithmetic.md)
- [Containers ✅](34_complex_numbers/04_containers.md)
- [Automatic differentiation ✅](34_complex_numbers/05_automatic_differentiation.md)
- [soa-vector and complex ✅](34_complex_numbers/06_soa_vector_and_complex.md)

## Fast Fourier Transform (FFT) ✅
- [`fft!` and `ifft!` ✅](35_fast_fourier_transform_fft/01_fft_and_ifft.md)
- [Conventions ✅](35_fast_fourier_transform_fft/02_conventions.md)
- [Precision and element types ✅](35_fast_fourier_transform_fft/03_precision_and_element_types.md)
- [The tile: AoS or SoA ✅](35_fast_fourier_transform_fft/04_the_tile_aos_or_soa.md)
- [Automatic differentiation ✅](35_fast_fourier_transform_fft/05_automatic_differentiation.md)
- [Building blocks (the prelude) ✅](35_fast_fourier_transform_fft/06_building_blocks_the_prelude.md)
- [How it is lowered ✅](35_fast_fourier_transform_fft/07_how_it_is_lowered.md)
- [Limits and refusals ✅](35_fast_fourier_transform_fft/08_limits_and_refusals.md)
- [Real input: two signals in one transform ✅](35_fast_fourier_transform_fft/09_real_input_two_signals_in_one_transform.md)
- [Not here (yet)](35_fast_fourier_transform_fft/10_not_here_yet.md)

## Fused Softmax 📝

## Builtin GPU Functions ✅

## NEEDS DOCUMENTATION - MOVE ✅

## Logging and Debugging ⚠️
- [Three Levels](39_logging_and_debugging/01_three_levels.md)
- [Compile Time Output and Assert ✅](39_logging_and_debugging/02_compile_time_output_and_assert.md)
- [`(die "disaster")` ✅](39_logging_and_debugging/03_die_disaster.md)
- [Runtime Asserts](39_logging_and_debugging/04_runtime_asserts.md)
- [Runtime Logging ✅](39_logging_and_debugging/05_runtime_logging.md)
- [Logging Utilities ⚠️](39_logging_and_debugging/06_logging_utilities.md)
- [The Log ✅](39_logging_and_debugging/07_the_log.md)

## Conditional Compilation ✅
- [defmacro ✅](40_conditional_compilation/01_defmacro.md)

## Assist defmacro Development 📝

## `defmacro` and `T`

## Static Analysys ✅
- [max-registers / warn-max-registers ✅](43_static_analysys/01_max_registers_warn_max_registers.md)
- [barrier deadlock checks ✅](43_static_analysys/02_barrier_deadlock_checks.md)

## Auto Differentiation (AD) ✅
- [`--differentiate` ✅](44_auto_differentiation_ad/01_differentiate.md)

## Foreign Function Interface (FFI) ✅
- [`def-foreign-function` ✅](45_foreign_function_interface_ffi/01_def_foreign_function.md)
- [pointers and handles: `c-pointer` ✅](45_foreign_function_interface_ffi/02_pointers_and_handles_c_pointer.md)
- [`base-ptr~` accessor ✅](45_foreign_function_interface_ffi/03_base_ptr_accessor.md)
- [handles ✅](45_foreign_function_interface_ffi/04_handles.md)
- [basic invocation ✅](45_foreign_function_interface_ffi/05_basic_invocation.md)
- [deferred invocation 📝](45_foreign_function_interface_ffi/06_deferred_invocation.md)

## Automatic Differentiation over the FFI Boundary
- [The VJP Signature Rule (vetted)](46_automatic_differentiation_over_the_ffi_boundary/01_the_vjp_signature_rule_vetted.md)
- [Signature mapping examples](46_automatic_differentiation_over_the_ffi_boundary/02_signature_mapping_examples.md)
- [Example 1 — A transcendental, no buffers](46_automatic_differentiation_over_the_ffi_boundary/03_example_1_a_transcendental_no_buffers.md)
- [Example 2 — A buffer op with shadow accumulation (the aggressive case)](46_automatic_differentiation_over_the_ffi_boundary/04_example_2_a_buffer_op_with_shadow_accumulation_the_aggressive_case.md)

## Topologically Aware Compilation ✅

## Hardware Profiles ✅
- [`def-hardware-profile`  ✅](48_hardware_profiles/01_def_hardware_profile.md)
- [`:mma-shapes` ✅](48_hardware_profiles/02_mma_shapes.md)
- [`:mma-lowerings` ✅](48_hardware_profiles/03_mma_lowerings.md)
- [`:stream-bytes-in-flight` ✅](48_hardware_profiles/04_stream_bytes_in_flight.md)
- [`:stream-occupancy-target` ✅](48_hardware_profiles/05_stream_occupancy_target.md)
- [Crisp predefined hardware profiles](48_hardware_profiles/06_crisp_predefined_hardware_profiles.md)
- [Probing Hardware Profile ✅](48_hardware_profiles/07_probing_hardware_profile.md)

## Topologically Aware Async
- [`make-async-barrier` ✅](49_topologically_aware_async/01_make_async_barrier.md)
- [`load-tile` ✅](49_topologically_aware_async/02_load_tile.md)
- [`load-tile-at` ✅](49_topologically_aware_async/03_load_tile_at.md)
- [`store-tile` ✅](49_topologically_aware_async/04_store_tile.md)
- [`store-tile-at` ✅](49_topologically_aware_async/05_store_tile_at.md)
- [`prefetch-tile` ✅](49_topologically_aware_async/06_prefetch_tile.md)
- [`await` ✅](49_topologically_aware_async/07_await.md)
- [`signal` ✅](49_topologically_aware_async/08_signal.md)
- [More Tile helpers ✅](49_topologically_aware_async/09_more_tile_helpers.md)
- [Crisp Terminology](49_topologically_aware_async/10_crisp_terminology.md)
- [Sync Operations ✅](49_topologically_aware_async/11_sync_operations.md)
- [Semaphore Operations 📝](49_topologically_aware_async/12_semaphore_operations.md)
- [semaphore-acquire](49_topologically_aware_async/13_semaphore_acquire.md)
- [semaphore-release](49_topologically_aware_async/14_semaphore_release.md)

## Clusters and Distributed Shared Memory
- [Semantics and multicasting](50_clusters_and_distributed_shared_memory/01_semantics_and_multicasting.md)

## Rings ✅
- [`ring-get` ✅](51_rings/01_ring_get.md)
- [`make-register-tile-ring` ✅](51_rings/02_make_register_tile_ring.md)
- [`make-async-barrier-ring` ✅](51_rings/03_make_async_barrier_ring.md)

## Warp Specialization ✅

## Matrix Multiplication ✅
- [`mma-lowering` ✅](53_matrix_multiplication/01_mma_lowering.md)
- [`make-register-tile` ✅](53_matrix_multiplication/02_make_register_tile.md)
- [matrix-multiply-tile-stride ✅](53_matrix_multiplication/03_matrix_multiply_tile_stride.md)
- [inner-dimension ✅](53_matrix_multiplication/04_inner_dimension.md)
- [outer-dimensions ✅](53_matrix_multiplication/05_outer_dimensions.md)
- [fill-tile ✅](53_matrix_multiplication/06_fill_tile.md)
- [Autodiff ✅](53_matrix_multiplication/07_autodiff.md)

## Matrix Multiplication Optimization — Two Vendor Arcs

## Optimizing NVIDIA MMA
- [Chapter 1 — Basic Matrix Multiply with async tile loading](55_optimizing_nvidia_mma/01_chapter_1_basic_matrix_multiply_with_async_tile_loading.md)
- [mma-accumulate-via-tile ✅](55_optimizing_nvidia_mma/02_mma_accumulate_via_tile.md)
- [map-elements! ✅ — fusing your own code into the epilogue](55_optimizing_nvidia_mma/03_map_elements_fusing_your_own_code_into_the_epilogue.md)
- [Fragment primitives (the low-level building blocks)](55_optimizing_nvidia_mma/04_fragment_primitives_the_low_level_building_blocks.md)
- [Matrix Multiply with pipelining ✅](55_optimizing_nvidia_mma/05_matrix_multiply_with_pipelining.md)
- [Matrix Multiply with Pipelining via Warp Specialization ✅](55_optimizing_nvidia_mma/06_matrix_multiply_with_pipelining_via_warp_specialization.md)

## Optimizing Intel MMA
- [Operand layout: Intel MMA operands must be `:row-major` ✅](56_optimizing_intel_mma/01_operand_layout_intel_mma_operands_must_be_row_major.md)
- [Reusing the "Ring" Meme](56_optimizing_intel_mma/02_reusing_the_ring_meme.md)
- [The Optimal Intel Pipelined MMA](56_optimizing_intel_mma/03_the_optimal_intel_pipelined_mma.md)
- [Why this is the optimal shape for Intel](56_optimizing_intel_mma/04_why_this_is_the_optimal_shape_for_intel.md)
- [Hopper warpgroup MMA — `make-wgmma-accumulator` ✅ + `wgmma-accumulate-via-tile` ✅](56_optimizing_intel_mma/05_hopper_warpgroup_mma_make_wgmma_accumulator_wgmma_accumulate_via_tile.md)
- [Blackwell tensor cores — `make-tcgen05-accumulator` ✅ + `tcgen05-accumulate-via-tile` ✅](56_optimizing_intel_mma/06_blackwell_tensor_cores_make_tcgen05_accumulator_tcgen05_accumulate_via_tile.md)

## Compiler Invocation and Options ✅
- [Output Targeting Options](57_compiler_invocation_and_options/01_output_targeting_options.md)
- [Other Flags](57_compiler_invocation_and_options/02_other_flags.md)
- [Compiliation Flags ✅](57_compiler_invocation_and_options/03_compiliation_flags.md)
- [Fast Compilation ✅](57_compiler_invocation_and_options/04_fast_compilation.md)

## Hoisting Code ✅

## C API for Runtime Compilation ✅
- [Shape of it ✅](59_c_api_for_runtime_compilation/01_shape_of_it.md)
- [What a caller can ask ✅](59_c_api_for_runtime_compilation/02_what_a_caller_can_ask.md)
- [Flags ✅](59_c_api_for_runtime_compilation/03_flags.md)
- [How it runs ✅](59_c_api_for_runtime_compilation/04_how_it_runs.md)
- [Dogfood: `--hoist-kernel=source` ✅](59_c_api_for_runtime_compilation/05_dogfood_hoist_kernelsource.md)
- [From Python: `crisp_gpu` and DLPack ✅](59_c_api_for_runtime_compilation/06_from_python_crisp_gpu_and_dlpack.md)

## APPENDIX #1 - Summary: set / get vars, storage handles, and structs

## APPENDIX #2 - Math with Quantized Ints and Microfloat
- [dot product and matmul 📝](61_appendix_2_math_with_quantized_ints_and_microfloat/01_dot_product_and_matmul.md)

## Acknowledgements ✅

## INDECES
- [def-](63_indeces/01_def.md)
- [control flow](63_indeces/02_control_flow.md)
- [Higher Order Function Operations](63_indeces/03_higher_order_function_operations.md)
- [Sorting](63_indeces/04_sorting.md)
- [Algorithms](63_indeces/05_algorithms.md)
- [Atomics](63_indeces/06_atomics.md)
- [Type Constraints](63_indeces/07_type_constraints.md)
- [other](63_indeces/08_other.md)
- [Hardware Operations](63_indeces/09_hardware_operations.md)
- [logging and debugging](63_indeces/10_logging_and_debugging.md)
- [static analysis](63_indeces/11_static_analysis.md)
- [hoisting and def-orchestration](63_indeces/12_hoisting_and_def_orchestration.md)
- [lisp](63_indeces/13_lisp.md)
- [To Do](63_indeces/14_to_do.md)
- [Memory](63_indeces/15_memory.md)
