# Agent notes for this repo

- Always create a branch and open a pull request instead of pushing to `main` directly,
  even though the repo owner's credentials can bypass the branch-protection rule requiring
  a PR. Push the branch, open the PR, and let normal review/merge happen rather than using
  that bypass.

- This is an Elixir project: always write unit tests before writing implementation code,
  and end-to-end tests too wherever that's feasible for the change. Write the failing
  test(s) first, confirm they fail for the expected reason, then write the code to make
  them pass.
