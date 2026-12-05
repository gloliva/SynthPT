public class Utils {
    fun static string joinPath(string prefix, string filename) {
        if (prefix.charAt2(prefix.length() - 1) != "/") {
            return prefix + "/" + filename;
        }

        return prefix + filename;
    }

    fun static int inList(string item, string list[]) {
        for (string elem : list) {
            if (item == elem) return true;
        }

        return false;
    }
}
