# Publish AxoWorld with GitHub Pages

The project includes `.github/workflows/deploy.yml`. It publishes `index.html` and `auth-config.js` whenever the `main` branch is updated.

1. Open the `outputs` folder in VS Code. It is already set up as a local Git repository.
2. In **Source Control**, stage the project files and make a commit.
3. Choose **Publish Branch** and publish it as a new repository called `axoworld`. For a free GitHub account, make the repository **public** to use GitHub Pages.
4. On GitHub, open the repository’s **Settings → Pages** and choose **GitHub Actions** as the publishing source.
5. Open the **Actions** tab and wait for **Publish AxoWorld to GitHub Pages** to finish. GitHub will show the public website URL in the completed deployment.
6. In Supabase, open **Authentication → URL Configuration**. Set **Site URL** to the website URL and add that same URL to **Redirect URLs**.

`auth-config.js` contains only the browser-safe publishable key. Never add a database password or Supabase secret/service-role key to this repository.

The published site is publicly reachable. The shared link is the invitation for this first version, so anyone the link is forwarded to can also join.
