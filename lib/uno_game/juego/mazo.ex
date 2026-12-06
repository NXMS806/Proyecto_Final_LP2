defmodule Mazo do # construye, baraja y reparte el mazo de cartas
  def crear(modo \\ :normal) do
    colores = [:rojo, :amarillo, :azul, :verde] # lista de átomos que son los colores de las cartas

    ceros = for color <- colores, do: Carta.crear(color, 0) # recorre la lista de colores y crea una carta con valor 0 para cada color

    normales_y_especiales =
      for color <- colores,
          valor <- [1, 2, 3, 4, 5, 6, 7, 8, 9, :salto, :reversa, :mas_dos], # 4 colores, 12 valores y dos copias de cada carta
          _copia <- 1..2 do # repite cada carta dos veces para tener dos copias de cada carta
        Carta.crear(color, valor)
      end

    comodines =
      for valor <- [:cambio_color, :mas_cuatro], _copia <- 1..4 do # 2 tipos de comodines, 4 copias de cada uno, color ninguno
        Carta.crear(:ninguno, valor)
      end

    castigos_extremos =
      if modo == :no_mercy do
        for valor <- [:mas_seis, :mas_diez], _copia <- 1..4 do # 4 copias de +6 y 4 copias de +10 solo en modo No Mercy
          Carta.crear(:ninguno, valor)
        end
      else
        []
      end

    ceros ++ normales_y_especiales ++ comodines ++ castigos_extremos # concatena las listas de cartas y devuelve el mazo completo
  end

  def barajar(maso) do
    Enum.shuffle(maso) # baraja el mazo de cartas de forma aleatoria, no se puede usar Enum.random porque no devuelve una lista, sino un elemento aleatorio de la lista,
                       # no modifica la lista original, sino que devuelve una nueva lista barajada
  end

  def robar(maso, cantidad) do
    Enum.split(maso, cantidad) # divide el mazo en dos listas, la primera con la cantidad de cartas a robar y la segunda con el resto del mazo
  end
end
