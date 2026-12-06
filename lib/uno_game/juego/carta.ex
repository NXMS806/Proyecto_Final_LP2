defmodule Carta do
  def crear(c, v) do #recibe el color y el valor de la carta y devuelve un mapa con esos valores
    %{color: c, valor: v} #color valor son átomos, además no se usa return porque map se devuelve automáticamente
  end
end
