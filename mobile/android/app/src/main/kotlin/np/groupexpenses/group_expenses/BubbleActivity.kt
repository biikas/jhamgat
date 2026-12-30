package np.groupexpenses.group_expenses

/**
 * One chat inside an Android chat bubble, floating over another app (a game, say). Same app and native channels
 * as MainActivity, but it opens straight on the chat the bubble belongs to.
 */
class BubbleActivity : MainActivity() {
    override fun getInitialRoute(): String {
        val gid = intent.getIntExtra("groupId", 0)
        return if (gid > 0) "/groups/$gid?bubble=1" else "/groups"
    }
}
