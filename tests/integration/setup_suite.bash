# bats runs this once per `bats tests/integration/*.bats` invocation; see tests/support/suite.bash.
source "$BATS_TEST_DIRNAME/../support/suite.bash"

setup_suite() { lbt_suite_up; }
teardown_suite() { lbt_suite_down; }
