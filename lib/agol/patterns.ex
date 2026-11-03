defmodule Agol.Patterns do
  @moduledoc "The pattern library (backlog #012, #015)."
  use Ash.Domain, otp_app: :agol

  resources do
    resource Agol.Patterns.Pattern do
      define :list_patterns, action: :read
      define :get_pattern_by_name, action: :read, get_by: [:name]
      define :upsert_pattern, action: :upsert
    end
  end
end
