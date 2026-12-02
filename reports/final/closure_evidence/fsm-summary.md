# RTL-derived FSM coverage

- Native FSM coverage (FSM-clean) **14/14 states, 12/12 arcs**.
- RTL-derived closure **CLOSED** with 0 open required points and 0 inventory mismatches.

Hit counts by run and excluded points are in [the matrix](transition_matrix.csv).

| Instance | States | State-changing arcs | Protocol events | Reset arcs | Invalid recovery |
| --- | ---: | ---: | ---: | ---: | ---: |
| l1_primary.0 | 7/7 | 12/12 | — | 6/6 | 1/1 |
| l1_primary.1 | 7/7 | 12/12 | — | 6/6 | 1/1 |
| l1_secondary.0 | 6/6 | 6/6 | — | 5/5 | 1/1 |
| l1_secondary.1 | 6/6 | 6/6 | — | 5/5 | 1/1 |
| directory.0 | 10/10 | 14/14 | — | 9/9 | 1/1 |
| directory.1 | 10/10 | 14/14 | — | 9/9 | 1/1 |
| directory.2 | 10/10 | 14/14 | — | 9/9 | 1/1 |
| directory.3 | 10/10 | 14/14 | — | 9/9 | 1/1 |
| shared_line.integrated | 14/14 | 33/33 | — | 13/13 | 1/1 |
| shared_line.block | 16/16 | 39/39 | — | 15/15 | 1/1 |
| snoop.0 | 6/6 | 9/9 | — | 5/5 | 1/1 |
| snoop.1 | 6/6 | 9/9 | — | 5/5 | 1/1 |
| mmio | 3/3 | 3/3 | 5/5 | 2/2 | 1/1 |
