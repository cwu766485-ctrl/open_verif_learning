// Compatibility aggregator for the subsystem scenario sequence.
// Cases are separated by verification scope under this directory.
`include "include/legal/coherence_cases.svh"
`include "include/legal/mshr_cases.svh"
`include "include/legal/replacement_cases.svh"
`include "include/legal/backpressure_cases.svh"
if (!$test$plusargs("natural_only")) begin : cov_non_natural_scopes
`include "include/whitebox/directory_cases.svh"
`include "include/whitebox/internal_interface_cases.svh"
`include "include/fault_injection/illegal_state_cases.svh"
`include "include/fault_injection/protocol_error_cases.svh"
`include "include/reset/reset_in_state_cases.svh"
end // cov_non_natural_scopes
