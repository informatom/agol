defmodule Agol.Patterns.Pattern do
  @moduledoc """
  A starting pattern for the screensaver.

  `kind: :rle` patterns store their cells as RLE text. `kind: :random` is the
  "random board" entry; its density comes from config (backlog #017).
  """
  use Ash.Resource,
    otp_app: :agol,
    domain: Agol.Patterns,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "patterns"
    repo Agol.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :upsert do
      accept [:name, :kind, :rle, :description]
      upsert? true
      upsert_identity :unique_name
      upsert_fields [:kind, :rle, :description, :updated_at]
    end
  end

  validations do
    validate present(:rle),
      where: [attribute_equals(:kind, :rle)],
      message: "is required for RLE patterns"

    validate Agol.Patterns.Validations.ValidRle, where: [attribute_equals(:kind, :rle)]
  end

  attributes do
    uuid_v7_primary_key :id

    attribute :name, :string, allow_nil?: false, public?: true

    attribute :kind, :atom,
      allow_nil?: false,
      public?: true,
      constraints: [one_of: [:rle, :random]]

    attribute :rle, :string, public?: true
    attribute :description, :string, public?: true

    timestamps()
  end

  identities do
    identity :unique_name, [:name]
  end
end
