defmodule Reglas do
  def valido?(carta, carta_centro, acumulado \\ 0) # si hay cartas por robar, solo se pueden jugar cartas de robo

  def valido?(%{valor: valor}, _carta_centro, acumulado) when acumulado > 0 do
    valor in [:mas_dos, :mas_cuatro, :mas_seis, :mas_diez]
  end

  def valido?(_carta, nil, 0), do: true # si no hay carta en el centro, cualquier carta es válida
  def valido?(%{valor: v}, %{valor: v}, 0), do: true # si el valor de la carta es igual al valor de la carta en el centro, es válida
  def valido?(%{color: v}, %{color: v}, 0), do: true # si el color de la carta es igual al color de la carta en el centro, es válida
  def valido?(%{color: :ninguno}, _, 0), do: true # si la carta es comodín, es válida
  def valido?(_, _, _), do: false # en cualquier otro caso, la carta no es válida
end
