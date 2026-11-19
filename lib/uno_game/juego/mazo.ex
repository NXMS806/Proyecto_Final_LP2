defmodule Mazo do
  def crear() do
    colores = [:rojo, :amarillo, :azul, :verde]

    ceros = for color <- colores, do: Carta.crear(color, 0)

    normales_y_especiales =
      for color <- colores,
          valor <- [1, 2, 3, 4, 5, 6, 7, 8, 9, :salto, :reversa, :mas_dos],
          _copia <- 1..2 do
        Carta.crear(color, valor)
      end

    comodines =
      for valor <- [:cambio_color, :mas_cuatro], _copia <- 1..4 do
        Carta.crear(:ninguno, valor)
      end

    ceros ++ normales_y_especiales ++ comodines
  end

  def barajar(maso) do
    Enum.shuffle(maso)
  end

  def robar(maso, cantidad) do
    Enum.split(maso, cantidad)
  end
end
