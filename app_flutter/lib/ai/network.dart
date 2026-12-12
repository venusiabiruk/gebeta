import 'package:gebeta/engine/game_state.dart';

/// The Gebeta network as the AI service sees it (guide section 6): it looks at a
/// position and names a legal hole. Loading the weights file and running the
/// layers belong to the class that implements this.
abstract class GebetaNetwork {
  /// A hole for state.player. The caller checks that it is a legal move.
  int chooseMove(GameState state);
}
