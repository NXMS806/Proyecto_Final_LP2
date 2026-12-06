defmodule EstadoJuego do  #define la estructura del estado del juego, con los jugadores, la carta en el centro, el pozo de cartas jugadas, el sentido del juego, el mazo de cartas, el turno actual, la fase del juego, el ganador y el acumulado de cartas por robar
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
    %EstadoJuego{fase: :esperando} #reciebe un estado de juego y devuelve un nuevo estado de juego con la fase en "esperando" y sin jugadores
  end

  def unirse_jugador(%EstadoJuego{} = estado, nombre) do
    nombre_limpio = String.trim(nombre) # limpia el nombre del jugador de espacios en blanco al inicio y al final

    cond do
      nombre_limpio == "" ->
        {:error, :nombre_vacio}

      Enum.any?(estado.jugadores, fn %Jugador{nombre: n} -> n == nombre_limpio end) -> # si el nombre del jugador ya existe en la lista de jugadores, devuelve un error
        {:error, :nombre_ya_existe}
        {:ok, estado}

      estado.fase != :esperando -> # si la fase del juego no es "esperando", significa que la partida ya ha comenzado, por lo que no se puede unir un nuevo jugador
        {:error, :partida_ya_iniciada}

      length(estado.jugadores) >= 8 -> # si la cantidad de jugadores es mayor o igual a 4, significa que la sala está llena, por lo que no se puede unir un nuevo jugador
        {:error, :sala_llena}

      true ->
        nuevo_id = length(estado.jugadores) # asigna un nuevo ID al jugador, que es igual a la cantidad de jugadores actuales
        nuevo_jugador = %Jugador{id: nuevo_id, nombre: nombre_limpio} # crea un nuevo jugador con el ID y el nombre limpio
        {:ok, %EstadoJuego{estado | jugadores: estado.jugadores ++ [nuevo_jugador]}} # devuelve un nuevo estado de juego con la lista de jugadores actualizada, agregando el nuevo jugador al final de la lista
    end
  end

  def iniciar_partida(%EstadoJuego{fase: :esperando} = estado) do # solo funciona si la fase del juego es "esperando", de lo contrario devuelve un error
    if length(estado.jugadores) >= 2 do # reparte cartas a los jugadores y cambia la fase del juego a "jugando" si hay al menos 2 jugadores, de lo contrario devuelve un error
      repartir_nueva_ronda(estado)
    else
      {:error, :faltan_jugadores}
    end
  end

  def iniciar_partida(%EstadoJuego{}), do: {:error, :ya_iniciada} # si la fase del juego no es "esperando", significa que la partida ya ha comenzado, por lo que no se puede iniciar una nueva partida

  def reiniciar_partida(%EstadoJuego{} = estado) do # solo funciona si la fase del juego es "jugando" o "finalizado", de lo contrario devuelve un error
    if length(estado.jugadores) >= 2 do
      repartir_nueva_ronda(estado)
    else
      {:error, :faltan_jugadores}
    end
  end

  defp repartir_nueva_ronda(%EstadoJuego{} = estado) do # reparte cartas a los jugadores y cambia la fase del juego a "jugando", reiniciando el mazo, el pozo, el turno, el sentido y el acumulado
    mazo_inicial = Mazo.barajar(Mazo.crear()) # crea un nuevo mazo de cartas y lo baraja de forma aleatoria

    {jugadores_listos, mazo_final} =
      Enum.map_reduce(estado.jugadores, mazo_inicial, fn %Jugador{} = j, mazo_actual -> # reparte 7 cartas a cada jugador y devuelve la lista de jugadores con sus manos actualizadas y el mazo restante
        {cartas, mazo_restante} = Mazo.robar(mazo_actual, 7)
        {%Jugador{j | mano: cartas, dijo_uno: false, poderes: [:comodin, :descartar]}, mazo_restante}
      end)

    {:ok,
     %EstadoJuego{ # devuelve un nuevo estado de juego con la lista de jugadores actualizada, el mazo restante, la carta en el centro, el pozo vacío, el sentido en 1, el turno en 0, la fase en "jugando", el ganador en nil y el acumulado en 0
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
    total = length(estado.jugadores) # calcula el total de jugadores en la partida
    nuevo_turno = rem(estado.turno + estado.sentido + total, total) # calcula el nuevo turno sumando el turno actual, el sentido del juego y el total de jugadores, y luego tomando el residuo de la división entre el total de jugadores para que el turno vuelva a 0 cuando llegue al final de la lista de jugadores
    %EstadoJuego{estado | turno: nuevo_turno} # devuelve un nuevo estado de juego con el turno actualizado
  end

  def jugar_carta(%EstadoJuego{fase: :jugando} = estado, id, carta, color_elegido \\ nil) do # el cuarto argumento es opcional y se usa solo si la carta es un comodín
    cond do # evalúa varias condiciones para determinar si la carta jugada es válida y si se puede jugar, devolviendo un error si no se cumple alguna de las condiciones
      id != estado.turno -> # no es tu turno, devuelve un error
        {:error, :no_es_tu_turno}

      not Reglas.valido?(carta, estado.carta_centro, estado.acumulado) -> # la carta no es válida según las reglas del juego, devuelve un error
        {:error, :carta_no_valida}

      carta.color == :ninguno and color_elegido not in [:rojo, :azul, :verde, :amarillo] -> # si la carta es un comodín y no se ha elegido un color válido, devuelve un error
        {:error, :falta_elegir_color}

      true -> # si se cumplen todas las condiciones, se procede a jugar la carta y actualizar el estado del juego
        jugador_actual = Enum.at(estado.jugadores, id) # obtiene el jugador actual según el ID proporcionado
        nueva_mano = List.delete(jugador_actual.mano, carta) # elimina la carta jugada de la mano del jugador actual, devolviendo una nueva lista de cartas sin la carta jugada
        mantener_uno = length(nueva_mano) == 1 and jugador_actual.dijo_uno # si el jugador tiene una carta en la mano y dijo UNO, mantiene el estado de haber dicho UNO, de lo contrario lo establece en false

        jugadores_m =
          List.update_at(estado.jugadores, id, fn %Jugador{} = jugador -> # actualiza la lista de jugadores reemplazando al jugador actual con una nueva estructura de jugador que tiene la mano actualizada y el estado de haber dicho UNO actualizado
            %Jugador{jugador | mano: nueva_mano, dijo_uno: mantener_uno}
          end)

        carta_en_mesa =
          if carta.color == :ninguno, do: %{carta | color: color_elegido}, else: carta # si la carta es un comodín, se establece el color elegido como el color de la carta en la mesa, de lo contrario se mantiene el color original de la carta

        nuevo_pozo =
          if is_nil(estado.carta_centro), # si no hay carta en el centro, el pozo se mantiene igual, de lo contrario se agrega la carta en el centro al pozo
            do: estado.pozo,
            else: [estado.carta_centro | estado.pozo]

        nuevo_estado = %EstadoJuego{ # devuelve un nuevo estado de juego con la lista de jugadores actualizada, la carta en el centro actualizada, el pozo actualizado y el mazo, sentido, turno, fase, ganador y acumulado sin cambios
          estado
          | jugadores: jugadores_m,
            carta_centro: carta_en_mesa,
            pozo: nuevo_pozo
        }

        if length(nueva_mano) == 0 do # si el jugador actual se quedó sin cartas, significa que ganó la partida, por lo que se cambia la fase del juego a "finalizado", se establece el ganador y se reinicia el acumulado
          {:ok, %EstadoJuego{nuevo_estado | fase: :finalizado, ganador: jugador_actual.nombre, acumulado: 0}}
        else
          {:ok, aplicar_efecto(nuevo_estado, carta)} # si el jugador actual todavía tiene cartas, se aplica el efecto de la carta jugada y se devuelve el nuevo estado del juego
        end
    end
  end

  def jugar_carta(%EstadoJuego{}, _id, _carta, _color), do: {:error, :partida_no_activa} # si la fase del juego no es "jugando", significa que la partida no está activa, por lo que no se puede jugar una carta

  def robar_carta(%EstadoJuego{fase: :jugando} = estado, id) do
    cond do # evalúa varias condiciones para determinar si el jugador puede robar una carta, devolviendo un error si no se cumple alguna de las condiciones
      id != estado.turno ->
        {:error, :no_es_tu_turno}

      is_nil(estado.carta_centro) ->
        {:error, :debes_tirar_la_primera_carta}

      true ->
        cantidad_a_robar = if estado.acumulado > 0, do: estado.acumulado, else: 1 # si hay cartas por robar, se roba la cantidad acumulada, de lo contrario se roba una carta

        case extraer_del_mazo(estado, cantidad_a_robar) do # retorna una tupla con las cartas robadas y el estado actualizado del juego, si no hay cartas disponibles devuelve un error
          {cartas_robadas, estado_con_mazo} when cartas_robadas != [] -> # desarma la tupla y verifica que haya cartas robadas
            nueva_mano = Enum.at(estado_con_mazo.jugadores, id).mano ++ cartas_robadas# obtiene el jugador , toma su mano actual y le agrega las cartas robadas, devolviendo una nueva lista de cartas

            jugadores_m =
              List.update_at(estado_con_mazo.jugadores, id, fn %Jugador{} = jugador -> # recorre la lista hasta la pos id y aplica la función que devuelve un nuevo jugador con la mano actualizada y el estado de haber dicho UNO en false
                %Jugador{jugador | mano: nueva_mano, dijo_uno: false}
              end)

            nuevo_estado = %EstadoJuego{ # nuevo estado con la penalización aplicada, el acumulado en 0 y el turno actualizado
              estado_con_mazo
              | jugadores: jugadores_m,
                acumulado: 0
            }

            {:ok, siguiente_turno(nuevo_estado)} # pasa de turno

          {[], _estado} ->
            {:error, :sin_cartas_disponibles}
        end
    end
  end

  def robar_carta(%EstadoJuego{}, _id), do: {:error, :partida_no_activa}

  def gritar_uno(%EstadoJuego{fase: :jugando} = estado, id) do # la fase debe ser jugando  y guarda el struct completo del jugador que grita uno y su id
    jugador = Enum.at(estado.jugadores, id) # devuelve el jugador que grita uno, si no existe devuelve nil

    if jugador && length(jugador.mano) in [1, 2] do # jugador es verdadero  si no es nil y cuenta la cantidad de cartas en la mano del jugador, si es 1 o 2 permite gritar uno
      jugadores_m =
        List.update_at(estado.jugadores, id, fn %Jugador{} = j -> # actualiza la lista de jugadores reemplazando al jugador que grita uno con una nueva estructura de jugador que tiene el estado de haber dicho UNO en true
          %Jugador{j | dijo_uno: true}
        end)

      {:ok, %EstadoJuego{estado | jugadores: jugadores_m}} # devuelve un nuevo estado de juego con la lista de jugadores actualizada, donde el jugador que gritó uno tiene su estado de haber dicho UNO en true
    else
      {:error, :solo_puedes_gritar_uno_con_1_o_2_cartas}
    end
  end

  def gritar_uno(%EstadoJuego{}, _id), do: {:error, :partida_no_activa}

  def acusar_uno(%EstadoJuego{fase: :jugando} = estado, acusador_id, acusado_id) do # usa el estado de juego el id del jugador que acusa y el id del jugador acusado
    acusado = Enum.at(estado.jugadores, acusado_id) # devuelve el jugador acusado, si no existe devuelve nil

    cond do
      is_nil(acusado) or acusador_id == acusado_id -> # no vale si el acusado no existe o si el acusador es el mismo que el acusado
        {:error, :acusacion_invalida}

      length(acusado.mano) == 1 and not acusado.dijo_uno -> # si la mano del acusado es de una carta y no dijo uno, se le aplica la penalización de robar 2 cartas
        {cartas_castigo, estado_con_mazo} = extraer_del_mazo(estado, 2)

        jugadores_m =
          List.update_at(estado_con_mazo.jugadores, acusado_id, fn %Jugador{} = j -> # actualiza la lista de jugadores reemplazando al jugador acusado con una nueva estructura de jugador que tiene la mano con las cartas de castigo agregadas y el estado de haber dicho UNO en false
            %Jugador{j | mano: j.mano ++ cartas_castigo, dijo_uno: false}
          end)

        {:ok, %EstadoJuego{estado_con_mazo | jugadores: jugadores_m}} # devuelve un nuevo estado de juego con la lista de jugadores actualizada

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

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :reversa}) do
    nuevo_sentido = estado.sentido * -1 # cambia el sentido del juego multiplicando el sentido actual por -1, si era 1 pasa a -1 y viceversa
    estado_final = %EstadoJuego{estado | sentido: nuevo_sentido} # actualiza el estado del juego con el nuevo sentido
    siguiente_turno(estado_final) # pasa al siguiente turno, que será el jugador anterior si el sentido es -1 o el jugador siguiente si el sentido es 1
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :salto}) do
    estado_final = siguiente_turno(estado) # pasa al siguiente turno dos veces, saltando al jugador siguiente
    siguiente_turno(estado_final)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :mas_dos}) do
    nuevo_estado = %EstadoJuego{estado | acumulado: estado.acumulado + 2} # aumenta el acumulado de cartas por robar en 2, para que el siguiente jugador tenga que robar 2 cartas
    siguiente_turno(nuevo_estado)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, %{valor: :mas_cuatro}) do
    nuevo_estado = %EstadoJuego{estado | acumulado: estado.acumulado + 4} # aumenta el acumulado de cartas por robar en 4, para que el siguiente jugador tenga que robar 4 cartas
    siguiente_turno(nuevo_estado)
  end

  def aplicar_efecto(%EstadoJuego{} = estado, _carta), do: siguiente_turno(estado) # si la carta no tiene efecto, pasa al siguiente turno sin cambiar el estado del juego

  defp extraer_del_mazo(%EstadoJuego{} = estado, cantidad) do # recibe el estado y la cantidad de cartas que se quieren sacar del mazo
    if length(estado.mazo) >= cantidad do # si el mazo alcanza para sacar la cantidad de cartas pedidas,
      {robadas, resto} = Mazo.robar(estado.mazo, cantidad) #se sacan del mazo
      {robadas, %EstadoJuego{estado | mazo: resto}} # y se devuelve el estado actualizado con el mazo restante
    else
      disponibles = estado.mazo # si no se guardan las cartas disponibles en el mazo
      faltantes = cantidad - length(disponibles) # se calculan las flatantes

      case estado.pozo do
        [] -> # si el pozo está vacío
          {disponibles, %EstadoJuego{estado | mazo: []}} # se devuelve el estado con el mazo vacío y las cartas disponibles, aunque no alcance para sacar la cantidad pedida

        pozo_con_cartas -> # si tiene cartas
          nuevo_mazo =
            pozo_con_cartas
            |> Enum.map(&restaurar_comodin/1) # toma el resultado del pozo y le aplica la función restaurar_comodin a cada carta, devolviendo una nueva lista de cartas con los comodines restaurados
            |> Enum.shuffle() # baraja las cartas del pozo de forma aleatoria, devolviendo una nueva lista de cartas barajada
            |> Mazo.barajar() # baraja las cartas del pozo de forma aleatoria, devolviendo una nueva lista de cartas barajada

          {extra, mazo_final} = Mazo.robar(nuevo_mazo, faltantes) # se roban las flatantes  del nevo mazo
          {disponibles ++ extra, %EstadoJuego{estado | mazo: mazo_final, pozo: []}} # se envia los disponibles y las extraidas y se devuelve el estado actualizado con el mazo final y el pozo vacío
      end
    end
  end

  defp restaurar_comodin(%{valor: valor} = carta) when valor in [:cambio_color, :mas_cuatro] do # extrae el valor de valor y guarda la carta completa, guard hace que solo se aplique a las cartas comodín, devolviendo una nueva carta con el color en ninguno
    %{carta | color: :ninguno}
  end

  defp restaurar_comodin(carta), do: carta # si la carta no es un comodín, se devuelve la carta tal cual, sin cambios
end
