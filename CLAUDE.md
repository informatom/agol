# agol – Another Game of Life

A multiplayer Game of Life built with Phoenix, LiveView and Ash. The project is in the exploration phase.

## Rules

- **Automated tests are always appreciated.** Write tests together with every new feature and change, without being asked. Run them and report the results.
  - Elixir: ExUnit (generation step function, game processes, Ash resources and actions, LiveViews).
  - TypeScript: Vitest (canvas hook, input handling, decoding updates), plus a `tsc --noEmit` type check.

## Working with decisions

- Open questions live in [backlog.md](backlog.md), numbered `#001`, `#002`, … Reference them by number.
- Decided questions and finished items move to [done.md](done.md) and keep their number.
- Check done.md before proposing something that may already be decided.

## Environment

- Development runs only in dev mode on the developer's laptop. Deployment is deferred (#016).
