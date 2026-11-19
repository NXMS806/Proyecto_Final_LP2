defmodule Reglas do
  def valido?(carta, carta_centro, acumulado \\ 0)

  def valido?(%{valor: valor}, _carta_centro, acumulado) when acumulado > 0 do
    valor in [:mas_dos, :mas_cuatro]
  end

  def valido?(_carta, nil, 0), do: true
  def valido?(%{valor: v}, %{valor: v}, 0), do: true
  def valido?(%{color: v}, %{color: v}, 0), do: true
  def valido?(%{color: :ninguno}, _, 0), do: true
  def valido?(_, _, _), do: false
end
