class RecommendationEngine {
  static String getAdvice(double temp, double hum) {
    if (temp > 30.0) {
      return "Suhu terlalu panas. Disarankan menyalakan pendingin ruangan atau kipas angin.";
    } else if (temp < 20.0) {
      return "Suhu cukup dingin. Matikan pendingin ruangan jika tidak diperlukan.";
    } else if (hum > 80.0) {
      return "Kelembapan terlalu tinggi. Pastikan ventilasi udara baik.";
    } else if (hum < 30.0) {
      return "Udara terlalu kering. Pertimbangkan penggunaan humidifier.";
    } else {
      return "Kondisi lingkungan optimal.";
    }
  }
}
