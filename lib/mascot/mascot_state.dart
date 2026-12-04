enum MascotState {
  idle(0),
  greeting(1),
  listening(2),
  thinking(3),
  speaking(4),
  empathy(5),
  success(6),
  error(7);

  const MascotState(this.riveValue);

  final double riveValue;
}
