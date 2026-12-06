defmodule EstadoJuego do  # define la estructura del estado del juego, con los jugadores, la carta en el centro, el pozo de cartas jugadas, el sentido del juego, el mazo de cartas, el turno actual, la fase del juego, el ganador, el acumulado de cartas por robar y el modo
  defstruct jugadores: [],
            carta_centro: nil,
            pozo: [],
            sentido: 1,
            mazo: [],
            turno: 0,
            fase: :esperando,
            ganador: nil,
            acumulado: 0,
            modo: :normal

  def nuevo_lobby(modo \\ :normal) do
    %EstadoJuego{fase: :esperando, modo: modo} # recibe el modo y devuelve un nuevo estado de juego con la fase en "esperando" y sin jugadores
  end

  def unirse_jugador(%EstadoJuego{} = estado, nombre) do
    nombre_limpio = String.trim(nombre) # limpia el nombre del jugador de espacios en blanco al inicio y al final

    cond do
      nombre_limpio == "" ->
        {:error, :nombre_vacio}

      Enum.any?(estado.jugadores, fn %Jugador{nombre: n} -> n == nombre_limpio end) -> # si el nombre del jugador ya existe en la lista de jugadores, devuelve un error
        {:error, :nombre_ya_existe}

      estado.fase != :esperando -> # si la fase del juego no es "esperando", significa que la partida ya ha comenzado, por lo que no se puede unir un nuevo jugador
        {:error, :partida_ya_iniciada}

      length(estado.jugadores) >= 10 -> # máximo 10 jugadores por sala
        {:error, :sala_llena}

      true ->
        nuevo_id = length(estado.jugadores) # asigna un nuevo ID al jugador, que es igual a la cantidad de jugadores actuales
        nuevo_jugador = %Jugador{id: nuevo_id, nombre: nombre_limpio} # crea un nuevo jugador con el ID y el nombre limpio
        {:ok, %EstadoJuego{estado | jugadores: estado.jugadores ++ [nuevo_jugador]}} # devuelve un nuevo estado de juego con la lista de jugadores actualizada
    end
  end

  def iniciar_partida(%EstadoJuego{fase: :esperando} = estado) do # solo funciona si la fase del juego es "esperando", de lo contrario devuelve un error
    if length(estado.jugadores) >= 2 do # reparte cartas a los jugadores y cambia la fase del juego a "jugando" si hay al menos 2 jugadores
      repartir_nueva_ronda(estado)
    else
      {:error, :faltan_jugadores}
    end
  end

  def iniciar_partida(%EstadoJuego{}), do: {:error, :ya_iniciada} # si la fase del juego no es "esperando", significa que la partida ya ha comenzado

  def reiniciar_partida(%EstadoJuego{} = estado) do # reinicia la ronda manteniendo los jugadores y el modo
    if length(estado.jugadores) >= 2 do
      repartir_nueva_ronda(estado)
    else
      {:error, :faltan_jugadores}
    end
  end

  defp repartir_nueva_ronda(%EstadoJuego{} = estado) do # reparte cartas a los jugadores y cambia la fase del juego a "jugando", reiniciando el mazo, el pozo, el turno, el sentido y el acumulado
    mazo_inicial = Mazo.barajar(Mazo.crear(estado.modo)) # crea un nuevo mazo según el modo y lo baraja

    {jugadores_listos, mazo_final} =
      Enum.map_reduce(estado.jugadores, mazo_inicial, fn %Jugador{} = j, mazo_actual -> # reparte 7 cartas a cada jugador
        {cartas, mazo_restante} = Mazo.robar(mazo_actual, 7)
        {%Jugador{j | mano: cartas, dijo_uno: false, poderes: [:comodin, :descartar]}, mazo_restante}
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
    buscar_siguiente_activo(estado, estado.turno, total)
  end

  defp buscar_siguiente_activo(%EstadoJuego{} = estado, _actual, 0), do: estado

  defp buscar_siguiente_activo(%EstadoJuego{} = estado, actual, intentos) do
    total = length(estado.jugadores)
    candidato = rem(actual + estado.sentido + total, total)
    jugador = Enum.at(estado.jugadores, candidato)

    if jugador != nil and length(jugador.mano) > 0 do
      %EstadoJuego{estado | turno: candidato}
    else
      buscar_siguiente_activo(estado, candidato, intentos - 1)
    end
  end

  def jugar_carta(%EstadoJuego{fase: :jugando} = estado, id, carta, opts \\ nil) do
    {color_elegido, objetivo_id} = extraer_opciones(opts)

    cond do
      id != estado.turno ->
        {:error, :no_es_tu_turno}

      not Reglas.valido?(carta, estado.carta_centro, estado.acumulado) ->
        {:error, :carta_no_valida}

      carta.color == :ninguno and color_elegido not in [:rojo, :azul, :verde, :amarillo] ->
        {:error, :falta_elegir_color}

      estado.modo == :no_mercy and carta.valor == 7 and not objetivo_valido?(estado, id, objetivo_id) ->
        {:error, :falta_elegir_objetivo}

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
          estado_con_efecto = aplicar_efecto(nuevo_estado, carta, id, objetivo_id)
          {:ok, verificar_eliminados_y_ganador(estado_con_efecto)}
        end
    end
  end

  def jugar_carta(%EstadoJuego{}, _id, _carta, _opts), do: {:error, :partida_no_activa}

  # Permite recibir tanto un átomo de color (:rojo) como una lista de opciones ([color: :rojo, objetivo: 1])
  defp extraer_opciones(nil), do: {nil, nil}
  defp extraer_opciones(color) when color in [:rojo, :azul, :verde, :amarillo], do: {color, nil}
  defp extraer_opciones(opts) when is_list(opts), do: {Keyword.get(opts, :color), Keyword.get(opts, :objetivo)}
  defp extraer_opciones(_), do: {nil, nil}

  defp objetivo_valido?(%EstadoJuego{} = estado, id, objetivo_id) do
    case Enum.at(estado.jugadores, objetivo_id || -1) do
      %Jugador{id: obj_id, mano: mano} -> obj_id != id and length(mano) > 0
      _ -> false
    end
  end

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

            nuevo_estado =
              %EstadoJuego{
                estado_con_mazo
                | jugadores: jugadores_m,
                  acumulado: 0
              }
              |> verificar_eliminados_y_ganador()

            if nuevo_estado.fase == :finalizado do
              {:ok, nuevo_estado}
            else
              {:ok, siguiente_turno(nuevo_estado)}
            end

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

        nuevo_estado =
          %EstadoJuego{estado_con_mazo | jugadores: jugadores_m}
          |> verificar_eliminados_y_ganador()

        {:ok, nuevo_estado}

      true ->
        {:error, :no_aplica_penalizacion}
    end
  end

  def acusar_uno(%EstadoJuego{}, _acusador, _acusado), do: {:error, :partida_no_activa}

  def usar_poder(%EstadoJuego{fase: :jugando} = estado, id, poder) do
    if Enum.at(estado.jugadores, id) do
      {:ok, aplicar_poder(estado, id, poder)}
    else
      {:error, :jugador_invalido}
    end
  end

  def usar_poder(%EstadoJuego{}, _id, _poder), do: {:error, :partida_no_activa}

  defp aplicar_poder(%EstadoJuego{} = estado, id, poder) do
    jugador = Enum.at(estado.jugadores, id)
    mano = jugador.mano
    color = color_de_mesa(estado)

    {nueva_mano, descartadas} =
      case poder do
        :comodin -> {[%{color: :ninguno, valor: :cambio_color} | mano], []}
        :mas_cuatro -> {[%{color: :ninguno, valor: :mas_cuatro} | mano], []}
        :mas_dos -> {[%{color: color, valor: :mas_dos} | mano], []}
        :salto -> {[%{color: color, valor: :salto} | mano], []}
        :reversa -> {[%{color: color, valor: :reversa} | mano], []}
        :descartar ->
          n = min(2, length(mano) - 1)
          Enum.split(mano, length(mano) - n)
        :quedar_uno -> Enum.split(mano, 1)
      end

    jugador_nuevo = %Jugador{jugador | mano: nueva_mano, dijo_uno: false}

    %EstadoJuego{
      estado
      | jugadores: List.replace_at(estado.jugadores, id, jugador_nuevo),
        pozo: descartadas ++ estado.pozo
    }
  end

  defp color_de_mesa(%EstadoJuego{carta_centro: nil}), do: :rojo
  defp color_de_mesa(%EstadoJuego{carta_centro: carta}), do: carta.color

  def aplicar_efecto(estado, carta, id \\ nil, objetivo_id \\ nil)

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :reversa}, _id, _objetivo_id) do
    nuevo_sentido = estado.sentido * -1
    estado_final = %EstadoJuego{estado | sentido: nuevo_sentido}
    siguiente_turno(estado_final)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :salto}, _id, _objetivo_id) do
    estado_final = siguiente_turno(estado)
    siguiente_turno(estado_final)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :mas_dos}, _id, _objetivo_id) do
    nuevo_estado = %EstadoJuego{estado | acumulado: estado.acumulado + 2}
    siguiente_turno(nuevo_estado)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :mas_cuatro}, _id, _objetivo_id) do
    nuevo_estado = %EstadoJuego{estado | acumulado: estado.acumulado + 4}
    siguiente_turno(nuevo_estado)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :mas_seis}, _id, _objetivo_id) do
    nuevo_estado = %EstadoJuego{estado | acumulado: estado.acumulado + 6}
    siguiente_turno(nuevo_estado)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :mas_diez}, _id, _objetivo_id) do
    nuevo_estado = %EstadoJuego{estado | acumulado: estado.acumulado + 10}
    siguiente_turno(nuevo_estado)
  end

  # Regla del 7 en modo No Mercy: intercambia la mano con el rival elegido
  def aplicar_efecto(%EstadoJuego{modo: :no_mercy} = estado, %{valor: 7}, id, objetivo_id)
      when not is_nil(id) and not is_nil(objetivo_id) do
    jugador = Enum.at(estado.jugadores, id)
    rival = Enum.at(estado.jugadores, objetivo_id)

    jugadores_m =
      estado.jugadores
      |> List.replace_at(id, %Jugador{jugador | mano: rival.mano, dijo_uno: false})
      |> List.replace_at(objetivo_id, %Jugador{rival | mano: jugador.mano, dijo_uno: false})

    siguiente_turno(%EstadoJuego{estado | jugadores: jugadores_m})
  end

  # Regla del 0 en modo No Mercy: rota todas las manos activas hacia el sentido del juego
  def aplicar_efecto(%EstadoJuego{modo: :no_mercy} = estado, %{valor: 0}, _id, _objetivo_id) do
    estado_rotado = rotar_manos_en_sentido(estado)
    siguiente_turno(estado_rotado)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, _carta, _id, _objetivo_id), do: siguiente_turno(estado)

  defp rotar_manos_en_sentido(%EstadoJuego{} = estado) do
    activos = Enum.filter(estado.jugadores, fn j -> length(j.mano) > 0 end)
    total_activos = length(activos)

    if total_activos < 2 do
      estado
    else
      manos = Enum.map(activos, & &1.mano)
      # Si sentido == 1, cada jugador recibe la mano del anterior (pasa la suya hacia adelante).
      # Si sentido == -1, cada jugador recibe la mano del siguiente (pasa la suya hacia atrás).
      desplazamiento = if estado.sentido == 1, do: -1, else: 1

      manos_rotadas =
        for idx <- 0..(total_activos - 1) do
          Enum.at(manos, rem(idx + desplazamiento + total_activos, total_activos))
        end

      reemplazos =
        Enum.zip(activos, manos_rotadas)
        |> Map.new(fn {jugador, nueva_mano} -> {jugador.id, nueva_mano} end)

      jugadores_m =
        Enum.map(estado.jugadores, fn j ->
          case Map.fetch(reemplazos, j.id) do
            {:ok, nueva_mano} -> %Jugador{j | mano: nueva_mano, dijo_uno: false}
            :error -> j
          end
        end)

      %EstadoJuego{estado | jugadores: jugadores_m}
    end
  end

  # Regla de piedad (No Mercy): quien tenga >= 25 cartas queda eliminado (mano vacía y sus cartas al pozo)
  defp verificar_eliminados_y_ganador(%EstadoJuego{modo: :no_mercy, fase: :jugando} = estado) do
    {jugadores_actualizados, cartas_eliminadas} =
      Enum.map_reduce(estado.jugadores, [], fn %Jugador{} = j, descarte_acc ->
        if length(j.mano) >= 25 do
          restauradas = Enum.map(j.mano, &restaurar_comodin/1)
          {%Jugador{j | mano: [], dijo_uno: false}, restauradas ++ descarte_acc}
        else
          {j, descarte_acc}
        end
      end)

    activos = Enum.filter(jugadores_actualizados, fn j -> length(j.mano) > 0 end)
    nuevo_pozo = cartas_eliminadas ++ estado.pozo

    case activos do
      [ultimo_en_pie] ->
        %EstadoJuego{
          estado
          | jugadores: jugadores_actualizados,
            pozo: nuevo_pozo,
            fase: :finalizado,
            ganador: ultimo_en_pie.nombre,
            acumulado: 0
        }

      _ ->
        %EstadoJuego{estado | jugadores: jugadores_actualizados, pozo: nuevo_pozo}
    end
  end

  defp verificar_eliminados_y_ganador(%EstadoJuego{} = estado), do: estado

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
            |> Enum.shuffle()
            |> Mazo.barajar()

          {extra, mazo_final} = Mazo.robar(nuevo_mazo, faltantes)
          {disponibles ++ extra, %EstadoJuego{estado | mazo: mazo_final, pozo: []}}
      end
    end
  end

  defp restaurar_comodin(%{valor: valor} = carta)
       when valor in [:cambio_color, :mas_cuatro, :mas_seis, :mas_diez] do
    %{carta | color: :ninguno}
  end

  defp restaurar_comodin(carta), do: carta
end
