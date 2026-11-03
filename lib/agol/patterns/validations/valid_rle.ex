defmodule Agol.Patterns.Validations.ValidRle do
  @moduledoc "Checks that the `rle` attribute parses as an RLE pattern."
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, _context) do
    case Ash.Changeset.get_attribute(changeset, :rle) do
      nil ->
        :ok

      rle ->
        case Agol.Life.RLE.parse(rle) do
          {:ok, _} -> :ok
          {:error, reason} -> {:error, field: :rle, message: reason}
        end
    end
  end
end
