defmodule EstadoJuego do
  defstruct jugadores: [],
            carta_centro: nil,
            pozo: [],
            sentido: 1,
            mazo: [],
            turno: 0,
            fase: :esperando,
            ganador: nil,
            acumulado: 0

  def nuevo_lobby() do
    %EstadoJuego{fase: :esperando}
  end

  def unirse_jugador(%EstadoJuego{} = estado, nombre) do
    nombre_limpio = String.trim(nombre)

    cond do
      nombre_limpio == "" ->
        {:error, :nombre_vacio}

      Enum.any?(estado.jugadores, fn %Jugador{nombre: n} -> n == nombre_limpio end) ->
        {:ok, estado}

      estado.fase != :esperando ->
        {:error, :partida_ya_iniciada}

      length(estado.jugadores) >= 4 ->
        {:error, :sala_llena}

      true ->
        nuevo_id = length(estado.jugadores)
        nuevo_jugador = %Jugador{id: nuevo_id, nombre: nombre_limpio}
        {:ok, %EstadoJuego{estado | jugadores: estado.jugadores ++ [nuevo_jugador]}}
    end
  end

  def iniciar_partida(%EstadoJuego{fase: :esperando} = estado) do
    if length(estado.jugadores) >= 2 do
      repartir_nueva_ronda(estado)
    else
      {:error, :faltan_jugadores}
    end
  end

  def iniciar_partida(%EstadoJuego{}), do: {:error, :ya_iniciada}

  def reiniciar_partida(%EstadoJuego{} = estado) do
    if length(estado.jugadores) >= 2 do
      repartir_nueva_ronda(estado)
    else
      {:error, :faltan_jugadores}
    end
  end

  defp repartir_nueva_ronda(%EstadoJuego{} = estado) do
    mazo_inicial = Mazo.barajar(Mazo.crear())

    {jugadores_listos, mazo_final} =
      Enum.map_reduce(estado.jugadores, mazo_inicial, fn %Jugador{} = j, mazo_actual ->
        {cartas, mazo_restante} = Mazo.robar(mazo_actual, 7)
        {%Jugador{j | mano: cartas, dijo_uno: false}, mazo_restante}
      end)

    {:ok,
     %EstadoJuego{
       estado
       | jugadores: jugadores_listos,
         mazo: mazo_final,
         carta_centro: nil,
         pozo: [],
         sentido: 1,
         turno: 0,
         fase: :jugando,
         ganador: nil,
         acumulado: 0
     }}
  end

  def siguiente_turno(%EstadoJuego{} = estado) do
    total = length(estado.jugadores)
    nuevo_turno = rem(estado.turno + estado.sentido + total, total)
    %EstadoJuego{estado | turno: nuevo_turno}
  end

  def jugar_carta(%EstadoJuego{fase: :jugando} = estado, id, carta, color_elegido \\ nil) do
    cond do
      id != estado.turno ->
        {:error, :no_es_tu_turno}

      not Reglas.valido?(carta, estado.carta_centro, estado.acumulado) ->
        {:error, :carta_no_valida}

      carta.color == :ninguno and color_elegido not in [:rojo, :azul, :verde, :amarillo] ->
        {:error, :falta_elegir_color}

      true ->
        jugador_actual = Enum.at(estado.jugadores, id)
        nueva_mano = List.delete(jugador_actual.mano, carta)
        mantener_uno = length(nueva_mano) == 1 and jugador_actual.dijo_uno

        jugadores_m =
          List.update_at(estado.jugadores, id, fn %Jugador{} = jugador ->
            %Jugador{jugador | mano: nueva_mano, dijo_uno: mantener_uno}
          end)

        carta_en_mesa =
          if carta.color == :ninguno, do: %{carta | color: color_elegido}, else: carta

        nuevo_pozo =
          if is_nil(estado.carta_centro),
            do: estado.pozo,
            else: [estado.carta_centro | estado.pozo]

        nuevo_estado = %EstadoJuego{
          estado
          | jugadores: jugadores_m,
            carta_centro: carta_en_mesa,
            pozo: nuevo_pozo
        }

        if length(nueva_mano) == 0 do
          {:ok, %EstadoJuego{nuevo_estado | fase: :finalizado, ganador: jugador_actual.nombre, acumulado: 0}}
        else
          {:ok, aplicar_efecto(nuevo_estado, carta)}
        end
    end
  end

  def jugar_carta(%EstadoJuego{}, _id, _carta, _color), do: {:error, :partida_no_activa}

  def robar_carta(%EstadoJuego{fase: :jugando} = estado, id) do
    cond do
      id != estado.turno ->
        {:error, :no_es_tu_turno}

      is_nil(estado.carta_centro) ->
        {:error, :debes_tirar_la_primera_carta}

      true ->
        cantidad_a_robar = if estado.acumulado > 0, do: estado.acumulado, else: 1

        case extraer_del_mazo(estado, cantidad_a_robar) do
          {cartas_robadas, estado_con_mazo} when cartas_robadas != [] ->
            nueva_mano = Enum.at(estado_con_mazo.jugadores, id).mano ++ cartas_robadas

            jugadores_m =
              List.update_at(estado_con_mazo.jugadores, id, fn %Jugador{} = jugador ->
                %Jugador{jugador | mano: nueva_mano, dijo_uno: false}
              end)

            nuevo_estado = %EstadoJuego{
              estado_con_mazo
              | jugadores: jugadores_m,
                acumulado: 0
            }

            {:ok, siguiente_turno(nuevo_estado)}

          {[], _estado} ->
            {:error, :sin_cartas_disponibles}
        end
    end
  end

  def robar_carta(%EstadoJuego{}, _id), do: {:error, :partida_no_activa}

  def gritar_uno(%EstadoJuego{fase: :jugando} = estado, id) do
    jugador = Enum.at(estado.jugadores, id)

    if jugador && length(jugador.mano) in [1, 2] do
      jugadores_m =
        List.update_at(estado.jugadores, id, fn %Jugador{} = j ->
          %Jugador{j | dijo_uno: true}
        end)

      {:ok, %EstadoJuego{estado | jugadores: jugadores_m}}
    else
      {:error, :solo_puedes_gritar_uno_con_1_o_2_cartas}
    end
  end

  def gritar_uno(%EstadoJuego{}, _id), do: {:error, :partida_no_activa}

  def acusar_uno(%EstadoJuego{fase: :jugando} = estado, acusador_id, acusado_id) do
    acusado = Enum.at(estado.jugadores, acusado_id)

    cond do
      is_nil(acusado) or acusador_id == acusado_id ->
        {:error, :acusacion_invalida}

      length(acusado.mano) == 1 and not acusado.dijo_uno ->
        {cartas_castigo, estado_con_mazo} = extraer_del_mazo(estado, 2)

        jugadores_m =
          List.update_at(estado_con_mazo.jugadores, acusado_id, fn %Jugador{} = j ->
            %Jugador{j | mano: j.mano ++ cartas_castigo, dijo_uno: false}
          end)

        {:ok, %EstadoJuego{estado_con_mazo | jugadores: jugadores_m}}

      true ->
        {:error, :no_aplica_penalizacion}
    end
  end

  def acusar_uno(%EstadoJuego{}, _acusador, _acusado), do: {:error, :partida_no_activa}

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :reversa}) do
    nuevo_sentido = estado.sentido * -1
    estado_final = %EstadoJuego{estado | sentido: nuevo_sentido}
    siguiente_turno(estado_final)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :salto}) do
    estado_final = siguiente_turno(estado)
    siguiente_turno(estado_final)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :mas_dos}) do
    nuevo_estado = %EstadoJuego{estado | acumulado: estado.acumulado + 2}
    siguiente_turno(nuevo_estado)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :mas_cuatro}) do
    nuevo_estado = %EstadoJuego{estado | acumulado: estado.acumulado + 4}
    siguiente_turno(nuevo_estado)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, _carta), do: siguiente_turno(estado)

  defp extraer_del_mazo(%EstadoJuego{} = estado, cantidad) do
    if length(estado.mazo) >= cantidad do
      {robadas, resto} = Mazo.robar(estado.mazo, cantidad)
      {robadas, %EstadoJuego{estado | mazo: resto}}
    else
      disponibles = estado.mazo
      faltantes = cantidad - length(disponibles)

      case estado.pozo do
        [] ->
          {disponibles, %EstadoJuego{estado | mazo: []}}

        pozo_con_cartas ->
          nuevo_mazo =
            pozo_con_cartas
            |> Enum.map(&restaurar_comodin/1)
            |> Mazo.barajar()

          {extra, mazo_final} = Mazo.robar(nuevo_mazo, faltantes)
          {disponibles ++ extra, %EstadoJuego{estado | mazo: mazo_final, pozo: []}}
      end
    end
  end

  defp restaurar_comodin(%{valor: valor} = carta) when valor in [:cambio_color, :mas_cuatro] do
    %{carta | color: :ninguno}
  end

  defp restaurar_comodin(carta), do: carta
end
